#!/usr/bin/env bash
# Day 19 · 练习 1（填空）· 重定向基本功
#
# 场景：值班时要把应用日志里的问题行收集成一份文件发给开发，
#       同时把一个「吵闹」程序的正常输出和错误输出分开保存。
#
# 要求（5 个 TODO，每个写 1 行，参考 README 第 2–5 节）：
#   TODO 1：把 data/app.log 里含 ERROR 的行写入 out/errors.txt（覆盖写）
#   TODO 2：把 data/app.log 里含 WARN 的行【追加】到 out/errors.txt 末尾
#   TODO 3：打印 out/errors.txt 的行数，屏幕上只能出现一个数字（不能带文件名）
#   TODO 4：运行 bash data/noisy.sh，
#           stdout 写入 out/noisy-out.txt，stderr 写入 out/noisy-err.txt（一行命令）
#   TODO 5：再运行一次 bash data/noisy.sh，把 stderr 丢掉，只让 stdout 显示在屏幕上
#
# 期望：整个脚本运行后，屏幕上（stdout）正好 3 行：
#   5
#   stdout: 第 1 行正常输出
#   stdout: 第 2 行正常输出
# 并且 stderr 什么都没有。
#
# 检查：bash day19-linux-pipes-redirection/check.sh

set -euo pipefail
cd "$(dirname "$0")" # 照抄即可：先进入脚本所在目录，下面的相对路径才找得到
mkdir -p out

# TODO 1
grep ERROR data/app.log > out/errors.txt
# TODO 2
grep WARN data/app.log >> out/errors.txt
# TODO 3
wc -l < out/errors.txt
# TODO 4
bash data/noisy.sh 1> out/noisy-out.txt 2> out/noisy-err.txt
# TODO 5
bash data/noisy.sh 2> /dev/null
