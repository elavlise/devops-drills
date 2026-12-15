#!/usr/bin/env bash
# =====================================================================
# 练习 1：填空（每个 TODO 写 1 行命令）
#
# 场景：你刚登上一台出问题的服务器，日志是 data/app.log。
#       先用最基本的命令把它「看一遍、搜一遍、数一遍」。
#
# 规则：
#   - 每个 TODO 下面写 1 行命令，直接把结果打印到屏幕上。
#   - 不要删 echo "--- N ---" 这些分隔行，check.sh 靠它们逐题判分。
#   - 文件路径一律写 data/app.log（在本课文件夹里运行）。
#   - head/tail/grep/wc 自己就能读文件，不要写成 cat 文件 | grep ...
#     （多余的 cat：能跑，但是面试和代码评审里会被点名的坏习惯）。
#
# 运行：bash ex1_view.sh      （在容器里或 Mac 上都行）
# 检查：bash check.sh         （在 Mac 上运行，会自动进容器检查）
# =====================================================================
set -euo pipefail

echo "--- 1 ---"
# TODO 1: 打印 data/app.log 的前 5 行
head -n 5 data/app.log

echo "--- 2 ---"
# TODO 2: 打印 data/app.log 的最后 3 行
tail -n 3 data/app.log

echo "--- 3 ---"
# TODO 3: 打印所有包含 ERROR 的行，并且每行前面带上行号（形如 7:2026-...）
grep -n 'ERROR' data/app.log

echo "--- 4 ---"
# TODO 4: 统计包含 ERROR 的行有几行，只输出一个数字
#         提示：不要用 grep ... | wc -l（shellcheck 会报 SC2126），grep 自己就能数
grep -c 'ERROR' data/app.log

echo "--- 5 ---"
# TODO 5: 输出 data/app.log 的总行数，只要数字，不要带文件名
wc -l < data/app.log

echo "--- 6 ---"
# TODO 6: 打印所有包含 timeout 的行，不区分大小写（Timeout / TIMEOUT 也要算）
grep -i "timeout" data/app.log
