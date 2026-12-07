#!/usr/bin/env bash
# =====================================================================
# 练习 2（改错）：一个「整理上传目录」的脚本，里面有 4 处错误
#
# 场景：incoming/ 是别人上传文件的落地目录。脚本要把文件归档到
#       archive/2026/12/ 下，然后删掉没用的临时目录 incoming/tmp。
#
# 期望的最终结果（在 /tmp/day07/ex2 下）：
#   archive/2026/12/report 2026.txt     ← 文件名里有空格
#   archive/2026/12/a.log
#   archive/2026/12/b.log
#   archive/2026/12/configs/db.conf     ← 整个 configs 目录被复制过来
#   incoming/configs/db.conf            ← 原目录保留（是复制不是移动）
#   incoming/tmp                        ← 必须已被删除
#
# 4 处错误都用「# BUG n（错误类型）」标在了出错行的正上方。
# 只改 BUG 下面那一行，不要删行，不要动「照抄」区。
# 因为有 set -e，脚本遇到第一个错误就会停下——修好一个，再运行看下一个。
# =====================================================================
set -euo pipefail

# ---------- 以下照抄，不要改 ----------
WORK=/tmp/day07/ex2
rm -rf "${WORK:?}"
mkdir -p "$WORK/incoming/configs" "$WORK/incoming/tmp"
cd "$WORK" || exit 1
touch "incoming/report 2026.txt" incoming/a.log incoming/b.log
touch incoming/configs/db.conf incoming/tmp/upload.part
# ---------- 以上照抄，不要改 ----------

# BUG 1（缺少选项：父目录不存在）
mkdir -p archive/2026/12

# BUG 2（引号问题：文件名里有空格）
mv "incoming/report 2026.txt" archive/2026/12/

# 这一行是对的，不用改
mv incoming/*.log archive/2026/12/

# BUG 3（缺少选项：复制的是目录）
cp -R incoming/configs archive/2026/12/

# BUG 4（缺少选项：删除的是目录）
rm -r incoming/tmp

echo "整理完成"
