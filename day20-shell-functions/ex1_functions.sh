#!/usr/bin/env bash
# =====================================================================
# Day 20 练习 1：函数基础（填空，共 4 个 TODO，每个写 1–2 行）
#
# 要求：
#   - 只改带 TODO 的地方，main 函数不要动。
#   - 每个 TODO 下面有一行占位代码（echo "TODO" 或 return 1），
#     把它替换成你的代码。
#
# 做完后预期：
#   不带参数运行  bash ex1_functions.sh
#     stdout 依次输出：
#       Hello, DevOps!
#       收到 3 个参数
#       收到 0 个参数
#       app.log 是日志文件
#       app.txt 不是日志文件
#       完成
#     退出码 0
#
#   带一个参数运行  bash ex1_functions.sh "磁盘满了"
#     stdout 什么都没有
#     stderr 输出：错误: 磁盘满了
#     退出码 1
# =====================================================================
set -euo pipefail

# TODO 1：greet 接收 1 个参数（名字），输出 "Hello, <名字>!"
#   写 1 行：用 local 声明局部变量 name，值是第 1 个参数。
greet() {
  # TODO 1 写在这一行（不用删任何东西，直接加一行）
  local name="$1"
  echo "Hello, ${name}!"
}

# TODO 2：count_args 输出它自己收到了几个参数，格式："收到 N 个参数"
#   写 1 行。提示：哪个特殊变量是「参数个数」？
count_args() {
  echo "收到 $# 个参数"
}

# TODO 3：is_log_file 判断第 1 个参数是不是以 .log 结尾的文件名。
#   是 → 函数返回 0（成功）；不是 → 返回非 0（失败）。
#   函数里不要 echo 任何东西——它只靠「退出码」回答问题。
#   写 1 行，替换掉下面的 return 1。
#   提示：[[ "$file" == *.log ]] 本身就有退出码。
is_log_file() {
  local file="$1"
  [[ "$file" == *.log ]]
}

# TODO 4：die 把 "错误: <消息>" 打印到 stderr（不是 stdout！），
#   然后以退出码 1 结束整个脚本。
#   写 2 行，替换掉下面的 echo "TODO"。
die() {
    echo "错误: $1" >&2
    exit 1
}

# ------------------------- 以下不要改 -------------------------
main() {
  # 如果脚本收到了参数，就把第 1 个参数当作错误消息调用 die（用来测试 die）
  if [[ $# -gt 0 ]]; then
    die "$1"
  fi

  greet "DevOps"
  count_args "a" "b c" "d"
  count_args

  if is_log_file "app.log"; then
    echo "app.log 是日志文件"
  fi
  if ! is_log_file "app.txt"; then
    echo "app.txt 不是日志文件"
  fi

  echo "完成"
}

main "$@"
