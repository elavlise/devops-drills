#!/usr/bin/env bash
# =====================================================================
# 练习 3（骨架）：日志清洁工 —— 用 find 查、备份、归档、清理
#
# 场景：服务器磁盘告警，你要先摸清 logs/ 的情况，备份，再归档旧日志、
#       清掉空目录和临时文件。这是 on-call 时真会干的活。
#
# 「照抄」区会准备好这样一个环境（在 /tmp/day07/ex3 下）：
#   logs/app/app-2026-11-01.log     30 天前   小
#   logs/app/app-today.log          今天      小
#   logs/nginx/access-old.log       30 天前   2M
#   logs/nginx/access.log           今天      10K
#   logs/nginx/error.log            今天      小
#   logs/legacy/old.log             30 天前   小
#   logs/backup.log/                ← 注意：这是一个【目录】，名字恰好以 .log 结尾，空的
#   logs/readme.txt                 30 天前   2M
#   tmp/a.tmp  tmp/b.tmp  tmp/keep.txt
#
# 规则：
#   - find 的起点统一写相对路径 logs 或 tmp（脚本已经 cd 到 /tmp/day07/ex3）
#   - -name 后面的通配符必须加单引号，例如 -name '*.log'
#   - 每个 TODO 写在对应的 echo 标题下面，不要改 echo 那几行
#   - TODO 1–4 只「查」，不准移动或删除任何东西
#
# 跳一跳：TODO 6 和 TODO 8 要求你把 README 第 9 节的 -exec 和 -delete 用对，
#         尤其注意 -delete 写在哪个位置（写错位置会删光！）。
# =====================================================================
set -euo pipefail

# ---------- 以下照抄，不要改：准备练习环境 ----------
WORK=/tmp/day07/ex3
rm -rf "${WORK:?}"
mkdir -p "$WORK/logs/app" "$WORK/logs/nginx" "$WORK/logs/legacy" "$WORK/logs/backup.log" "$WORK/tmp"
cd "$WORK" || exit 1
touch logs/app/app-today.log logs/nginx/error.log tmp/a.tmp tmp/b.tmp tmp/keep.txt
truncate -s 10K logs/nginx/access.log
truncate -s 2M logs/nginx/access-old.log logs/readme.txt
touch logs/app/app-2026-11-01.log logs/legacy/old.log
touch -d "30 days ago" logs/app/app-2026-11-01.log logs/legacy/old.log logs/nginx/access-old.log logs/readme.txt logs/backup.log
# ---------- 以上照抄，不要改 ----------

echo "== 1. 所有 .log 文件 =="
# TODO 1：列出 logs 下所有名字以 .log 结尾的【普通文件】（目录不算）
find logs -type f -name '*.log'

echo "== 2. 超过 7 天没修改过的 .log 文件 =="
# TODO 2：在 TODO 1 的基础上，再加「修改时间超过 7 天」的条件
find logs -type f -name '*.log' -mtime +7

echo "== 3. 最近 1 天内修改过的 .log 文件 =="
# TODO 3：在 TODO 1 的基础上，再加「修改时间在 1 天以内」的条件
find logs -type f -name '*.log' -mtime -1

echo "== 4. 大于 1M 的文件 =="
# TODO 4：列出 logs 下所有大于 1M 的普通文件（任何文件名都算）
find logs -size +1M

echo "== 5. 备份 =="
# TODO 5：动手前先备份。建目录 backup，再把整个 logs 目录复制为 backup/logs-before
#         要求：用能保留修改时间等属性的复制方式（2 行）
mkdir -p backup
cp -a logs backup/logs-before

echo "== 6. 归档旧日志 =="
# TODO 6：建目录 archive，再把 TODO 2 找到的那些文件全部移动到 archive/ 下
#         要求：用 find ... -exec mv ... 一次完成移动，不准一个一个手写 mv（2 行）
mkdir -p archive
find logs -type f -name '*.log' -mtime +7 -exec mv {} archive/ \;

echo "== 7. 删除 logs 下的空目录 =="
# TODO 7：用 find 删除 logs 下所有空目录（1 行）
find logs -type d -empty -delete

echo "== 8. 删除 tmp 下的 .tmp 文件 =="
# TODO 8：删除 tmp 下所有 .tmp 普通文件，并且【边删边打印】被删的文件名（1 行）
#         keep.txt 必须保留
find tmp -type f -name '*.tmp' -print -delete

echo "练习 3 执行完毕"
