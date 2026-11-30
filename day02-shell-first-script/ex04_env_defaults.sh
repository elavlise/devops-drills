#!/usr/bin/env bash

#
# 练习 04：默认值、必填变量，以及 set -u 怎么帮你抓拼写错误
#
# 场景：部署脚本从环境变量读配置。
#   DEPLOY_TARGET  必填。没设置或为空 → 立即退出，退出码非 0，
#                  stderr 的报错里要包含 "DEPLOY_TARGET"，stdout 什么都不能打印。
#   LOG_LEVEL      选填。没设置或为空 → 用 info。
#
# 期望：
#   $ DEPLOY_TARGET=prod-cluster bash ex04_env_defaults.sh
#   log level: info
#   target: prod-cluster
#
#   $ LOG_LEVEL=debug DEPLOY_TARGET=prod-cluster bash ex04_env_defaults.sh
#   log level: debug
#   target: prod-cluster
#
#   $ bash ex04_env_defaults.sh; echo "exit=$?"
#   （stderr 里一条包含 DEPLOY_TARGET 的报错）
#   exit=1
#
# 注意：在 zsh 里先运行 unset DEPLOY_TARGET LOG_LEVEL，确保你的终端里没有残留这两个变量。
#
# 做完后删掉 "# I AM NOT DONE"，运行：./check.sh 4

set -euo pipefail

# TODO 1: DEPLOY_TARGET 是必填项。现在的写法在 set -u 下会报
#   "DEPLOY_TARGET: unbound variable"——虽然也退出了，但报错信息对使用者毫无帮助，
#   而且变量为空字符串时根本不会报错。
#   改成：没设置或为空时，打印一句清楚的错误信息并退出。
#   提示：${VAR:?错误信息}
deploy_target="${DEPLOY_TARGET:?DEPLOY_TARGET is required, e.g. DEPLOY_TARGET=prod-cluster}"

# TODO 2: LOG_LEVEL 是选填项。没设置或为空时用 info。
#   提示：${VAR:-默认值}
log_level="${LOG_LEVEL:-info}"

printf 'log level: %s\n' "$log_level"

# TODO 3: 修好前两个 TODO 后再运行，你会看到 "deploy_tagret: unbound variable"。
#   这就是 set -u 帮你抓到的拼写错误。没有 set -u 的话，这里会静默打印 "target: "。修掉它。
printf 'target: %s\n' "$deploy_target"
