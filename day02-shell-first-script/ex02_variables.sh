#!/usr/bin/env bash

#
# 练习 02：变量赋值与引用
#
# 期望 stdout（两行，一字不差）：
#   Deploying web-api v1.4.2 to staging
#   Artifact: web-api_v1.4.2.tar.gz
#
# 规则：
#   - artifact 必须用前面的变量拼出来，不准把 "web-api_v1.4.2" 写死。
#     check.sh 会把 app_name、version 换成别的值再跑一遍，写死的话会被抓出来。
#   - 打印用 printf，变量引用一律加双引号。
#
# 做完后删掉 "# I AM NOT DONE"，运行：./check.sh 2

set -euo pipefail

# TODO 1: 这行赋值有语法错误。Bash 把它当成了「运行一个叫 app_name 的命令」。修好它。
app_name="web-api"

# TODO 2: 定义变量 version，值为 1.4.2
version="1.4.2"
# TODO 3: 定义变量 env_name，值为 staging
evn_name="staging"
# TODO 4: 定义变量 artifact，值由 app_name 和 version 拼成：web-api_v1.4.2.tar.gz
#   提示：变量名后面紧跟着字母、数字或下划线时，必须写成 ${变量名}，
#   否则 Bash 会把 "$app_name_v" 整个当成一个叫 app_name_v 的变量。
artifact="${app_name}_v${version}.tar.gz"
# TODO 5: 用 printf 打印上面要求的两行。
#   提示：printf 'Deploying %s v%s to %s\n' "$app_name" ...
printf 'Deploying %s v%s to %s\n' "${app_name}" "${version}" "${evn_name}"
printf 'Artifact: %s\n' "${artifact}"
