#!/usr/bin/env bash
# =====================================================================
# 练习 1（填空）：给一个应用搭目录骨架，并做一次「改名前的备份」
#
# 场景：新服务器上要部署一个 app，按团队规范建好目录，
#       放好空的配置文件和日志文件，改动前先整体备份一份。
#
# 要求（每个 TODO 只写 1–2 行）：
#   TODO 1：用【一条】mkdir 命令建出三个目录：
#           app/config   app/logs   app/data/cache
#           必须用 -p 和花括号 {…}（README 第 2 节）
#   TODO 2：创建两个空文件：app/config/app.conf 和 app/logs/app.log
#   TODO 3：把 app/config/app.conf 复制一份，名字叫 app/config/app.conf.bak
#   TODO 4：把整个 app 目录复制一份，叫 app-backup（和 app 并列）
#   TODO 5：把 app/logs/app.log 改名为 app/logs/app-2026-12-07.log
#           （只改 app 里的，app-backup 里的保持原名）
#
# 注意：TODO 必须按顺序写，顺序会影响最终结果（想想为什么）。
# 自查：在容器里运行 bash ex1_build_layout.sh，再运行
#       find /tmp/day07/ex1 | sort 看结果对不对。
# =====================================================================
set -euo pipefail

# ---------- 以下照抄，不要改 ----------
WORK=/tmp/day07/ex1
rm -rf "${WORK:?}"          # 每次运行先清空练习目录，保证结果可重复
mkdir -p "$WORK"
cd "$WORK" || exit 1        # || exit 1：cd 失败就退出（Shell 第 2 课详讲）
# ---------- 以上照抄，不要改 ----------

# TODO 1：一条 mkdir 建出 app/config  app/logs  app/data/cache
mkdir -p app/{config,logs,data/cache}

# TODO 2：创建空文件 app/config/app.conf 和 app/logs/app.log
touch app/config/app.conf app/logs/app.log

# TODO 3：复制 app/config/app.conf 为 app/config/app.conf.bak
cp app/config/app.conf app/config/app.conf.bak

# TODO 4：把整个 app 目录复制为 app-backup
cp -a app app-backup

# TODO 5：把 app/logs/app.log 改名为 app/logs/app-2026-12-07.log
mv app/logs/app.log app/logs/app-2026-12-07.log

echo "练习 1 执行完毕"
