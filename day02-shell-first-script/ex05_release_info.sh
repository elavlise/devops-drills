#!/usr/bin/env bash

#
# 练习 05（小实战）：生成发布信息文件 release-info.txt
#
# 背景：CI 打完一个包之后，常会写一个小文件，记录「哪个应用、什么版本、什么时候、谁打的」。
#       之后部署和排障时打开它就知道线上跑的到底是哪个包。
#
# 输入（全部来自环境变量）：
#   APP_NAME  必填。没设置或为空 → 立即退出，退出码非 0，stderr 的报错要包含 "APP_NAME"，
#             而且这种情况下【绝不能】创建任何目录或文件（先校验，再干活）。
#   VERSION   选填，默认 0.0.1
#   OUT_DIR   选填，默认 ./out    （注意：路径里可能有空格）
#
# 要做的事（自己从零写，下面只给了骨架）：
#   TODO 1: 把 3 个环境变量读进小写变量 app_name、version、out_dir，并设为 readonly。
#   TODO 2: 用命令替换取得两个值：
#             当前 UTC 时间，格式形如 2026-11-30T10:00:00Z   命令：date -u +%Y-%m-%dT%H:%M:%SZ
#             当前用户名                                       命令：id -un
#           注意：readonly x="$(命令)" 会吞掉命令的失败（README 讲了原因），先赋值，再单独 readonly。
#   TODO 3: 创建输出目录（目录已存在时不能报错）。
#   TODO 4: 把下面 4 行写进 "<out_dir>/release-info.txt"。重复运行要覆盖旧内容，不能追加：
#             app=<APP_NAME>
#             version=<VERSION>
#             built_at=<UTC 时间>
#             built_by=<用户名>
#   TODO 5: 最后在 stdout 打印一行：wrote <out_dir>/release-info.txt
#           （默认情况下就是：wrote ./out/release-info.txt）
#
# 自己试跑（在 zsh 里）：
#   cd "$(mktemp -d)"
#   APP_NAME="web api" VERSION=2.0.0 OUT_DIR="./my out" bash ~/devops-drills/day02-shell-first-script/ex05_release_info.sh
#   cat "./my out/release-info.txt"
#   bash ~/devops-drills/day02-shell-first-script/ex05_release_info.sh; echo "exit=$?"   # 应失败并提到 APP_NAME
#   ls -A                                                                            # 失败那次不应多出 out 目录
#
# 做完后删掉 "# I AM NOT DONE"，运行：./check.sh 5

set -euo pipefail

# TODO: 从这里开始写
readonly app_name=${APP_NAME:?APP_NAME is required, e.g. APP_NAME=web-api}
readonly version=${VERSION:-0.0.1}
readonly out_dir=${OUT_DIR:-./out}
userid="$(id -un)"
time="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
readonly userid time
mkdir -p "$out_dir"
printf 'app=%s\nversion=%s\nbuilt_at=%s\nbuilt_by=%s\n' "${app_name}" "${version}" "${time}" "${userid}" > "${out_dir}/release-info.txt"
printf 'wrote %s\n' "${out_dir}/release-info.txt"
