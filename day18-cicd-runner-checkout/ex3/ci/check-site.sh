#!/usr/bin/env bash
# Day 18 · 练习 3（小实战，上半部分）· 站点检查脚本
#
# CI 会在 runner 上执行这个脚本（见 .github/workflows/day18-ex3-site-ci.yml）。
#
# 用法（在 day18-cicd-runner-checkout/ex3 目录下）：
#   ./ci/check-site.sh site
#
# 需求：
#   - 参数 1 是站点目录；要检查的文件是 <站点目录>/index.html（已存进变量 index）
#   - 文件不存在          → 往 stderr 打印  ERROR: 找不到 <文件路径>          ，退出码 1
#   - 文件里没有 <title>  → 往 stderr 打印  ERROR: <文件路径> 缺少 <title>    ，退出码 1
#   - 都没问题            → 往 stdout 打印  OK: <文件路径> 检查通过           ，退出码 0（最后一行已写好）
#   - 失败时 stdout 必须什么都不输出
#
# TODO 0（不是写代码）：给这个文件加可执行权限，并让 git 记住它（README 第 5 节）。
#                       否则 CI 里执行它会 Permission denied（exit code 126）。

set -euo pipefail

# 照抄即可（Shell 第 4 课详讲 $1 和默认值）：没传参数时默认检查 site 目录
site_dir="${1:-site}"
index="$site_dir/index.html"

# TODO 1：如果 "$index" 不是一个普通文件 → 把错误信息打到 stderr，以退出码 1 退出。
#         提示：[[ ! -f ... ]]（Shell 第 2 课）；echo "..." >&2（README 第 6 节）
if [[ ! -f $index ]]; then
    echo "ERROR: 找不到 ${index}" >&2
    exit 1
fi

# TODO 2：如果 "$index" 里找不到 <title> → 把错误信息打到 stderr，以退出码 1 退出。
#         提示：if 后面可以直接放 grep -q 命令，用 ! 取反（README 第 4 节）
if ! grep -q '<title>' "$index"; then
    echo "ERROR: ${index} 缺少 <title>" >&2
    exit 1
fi

echo "OK: $index 检查通过"
