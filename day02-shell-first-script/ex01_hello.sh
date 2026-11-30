#!/usr/bin/env bash
#
# 练习 01：第一个可执行脚本
#
# 要求：
#   1. 在文件的【第 1 行】加上 shebang：#!/usr/bin/env bash
#      注意：必须是整个文件的第一行，它上面不能有任何东西（包括空行和注释）。
#   2. 紧跟在 shebang 下面（注释可以夹在中间）打开严格模式：set -euo pipefail
#   3. 用 printf 打印一行（结尾要有换行）：
#        Hello, DevOps!
#      不要用 echo，原因见 README「printf 和 echo」一节。
#   4. 给这个文件加上可执行权限，让 ./ex01_hello.sh 能直接运行。
#      提示：chmod，只给需要的权限，见 README。
#
# 做完后删掉第 1 行的 "# I AM NOT DONE"（然后把 shebang 放到最上面），运行：
#   ./check.sh 1

# TODO: 下面这行用的是 echo，而且输出内容也不对。改成符合要求的写法。

set -euo pipefail

printf 'Hello, DevOps!\n'

chmod +x ex01_hello.sh
