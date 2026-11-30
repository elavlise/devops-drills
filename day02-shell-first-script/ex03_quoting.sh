#!/usr/bin/env bash

#
# 练习 03：引号 —— Shell 里最容易出事故的地方
#
# 这个脚本在「当前目录」下建目录和文件。
# check.sh 会在一个临时目录里运行它，不会弄脏你的仓库。
# 你自己试跑时也建议先 cd 到 /tmp 下的一个空目录。
#
# 期望 stdout（3 行，一字不差，最后一行是今天的日期）：
#   Literal: $HOME
#   Saved to: monthly reports/summary.txt
#   Date: 2026-11-30
#
# 期望副作用：
#   - 当前目录下只多出【一个】目录，名字是 "monthly reports"（中间有空格）
#   - 里面有文件 summary.txt，内容只有一行：status=ok
#   - 连续运行两次，第二次也必须成功（不能因为目录已存在而报错）
#   - 第 2 行必须用变量 report_dir 拼出来，不准写死（check.sh 会换值再跑一遍）
#
# 做完后删掉 "# I AM NOT DONE"，运行：./check.sh 3

set -euo pipefail

report_dir="monthly reports"

# TODO 1: 这行没加引号，会建出 monthly 和 reports 两个目录。修好它。
mkdir -p -- "$report_dir"

# TODO 2: 在 report_dir 目录里创建 summary.txt，内容一行：status=ok
#   用 printf 加 > 重定向。整条路径都要在双引号里。
printf 'status=ok\n' > "${report_dir}/summary.txt"
# TODO 3: 原样打印：Literal: $HOME   （$HOME 不能被展开成你的家目录）
#   提示：用单引号。shellcheck 会对这一行报 SC2016
#   （意思是「单引号里的 $ 不会展开，你是不是写错了？」）。
#   这里是故意不展开的，所以在这一行的【正上方】加一行：
#     # shellcheck disable=SC2016
#   这是告诉 shellcheck：我知道，我是故意的。
 #shellcheck disable=SC2016
printf 'Literal: $HOME\n'
# TODO 4: 打印：Saved to: monthly reports/summary.txt
#   路径部分要用 report_dir 拼出来。
printf 'Saved to: %s\n' "${report_dir}/summary.txt"
# TODO 5: 用命令替换 $(...) 把今天的日期（命令：date +%F）存进变量 today，
#   再打印：Date: <today>
today="$(date +%F)"
printf 'Date: %s\n' "$today"
