#!/usr/bin/env bash
# ============================================================
# 练习 2：修 bug —— 给任意一个运行中的容器做"体检"
# ------------------------------------------------------------
# 用法：bash ex2_inspect.sh <容器名>
#
# 期望输出（恰好 3 行，格式一字不差）：
#   status=running
#   os=Alpine Linux v3.20        ← 容器里 /etc/os-release 的 PRETTY_NAME
#   last_log=<该容器日志的最后一行，不管它写在 stdout 还是 stderr>
#
# 额外要求：
#   - 没给参数时：把用法打印到 stderr，并以退出码 2 退出
#   - 容器不存在时：脚本必须以非 0 退出码失败（set -e 会帮你做到）
#   - 必须能在"没有终端"的环境（CI、cron、check.sh）里运行
#   - shellcheck 零警告
#
# 下面的代码有 4 处 bug，每处都标了 TODO。逐个修好，不要整段重写。
# 自测：先 bash ex1_run.sh 起一个 drill-web，再 bash ex2_inspect.sh drill-web
# ============================================================
set -euo pipefail

# TODO(1): 不给参数时，这一行会报 "unbound variable" 直接崩掉，用户看不懂。
#          在它前面加一段判断：参数个数不是 1，就把用法打印到 stderr，然后 exit 2。
#          提示：$# 是参数个数；可以用这个结构：
#                if [[ 条件 ]]; then
#                  ...
#                fi
#          打印到 stderr：echo "..." >&2

if [[ $# -ne 1 ]]; then
  echo "exit erro $0" >&2
  exit 2
fi

name="$1"
# TODO(2): 容器名被写死了，传什么参数都只查 drill-web。改成用变量 name。
status=$(docker inspect --format '{{.State.Status}}' "$name")

# TODO(3): 在终端里手动跑没问题，一放进 CI / cron 就报
#          "the input device is not a TTY"
#          （新版 Docker 写作 "cannot attach stdin to a TTY-enabled container
#           because stdin is not a terminal"）。找出原因并修好。
# 下面这行注释是告诉 shellcheck：$PRETTY_NAME 是故意放在单引号里的，
# 它要交给容器里的 sh 去展开，而不是在你的 Mac 上展开。保留它。
# shellcheck disable=SC2016
os=$(docker exec "$name" sh -c '. /etc/os-release && printf "%s\n" "$PRETTY_NAME"')

# TODO(4): 两个问题：
#   a) 程序写到 stderr 的日志（大多数报错都在这里）被漏掉了；
#   b) 先把全部日志读出来再 tail，日志有几个 G 时会非常慢。
#   用 docker logs 自带的参数只取最后 1 行，并把 stderr 合并进来。
last_log=$(docker logs --tail 1 "$name" 2>&1)

printf 'status=%s\nos=%s\nlast_log=%s\n' "$status" "$os" "$last_log"
