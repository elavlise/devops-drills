#!/usr/bin/env bash
# =====================================================================
# Day 20 练习 2：改错（共 4 处 BUG，每处都标了位置和错误类型）
#
# 这个脚本现在一运行就报错。修好 4 个 BUG，让下面这条命令：
#   bash ex2_fix_me.sh "hello world" foo
# 输出（stdout）恰好是：
#   第 1 个参数: hello world
#   第 2 个参数: foo
#   临时计数从 0 开始
#   Hi, Bob
#   total = 10
# 并且退出码为 0、shellcheck 零警告。
#
# 规则：只改标了 BUG 的地方（BUG 1 需要「挪动」一行），其他别动。
# =====================================================================
set -euo pipefail

total=10



print_args() {
  local i=1
  local arg
  for arg in "$@"; do   # BUG 2（错误类型：引号）
    echo "第 ${i} 个参数: ${arg}"
    i=$((i + 1))
  done
}



make_greeting() {
  echo "Hi, $1"
}

show_temp() {
  local total=0   # BUG 3（错误类型：变量作用域）——这里只想要一个函数内部的临时变量，不该改掉全局的 total
  echo "临时计数从 ${total} 开始"
}

# ↓ BUG 1 修好后，print_args 的调用应该在这里
print_args "$@"   # BUG 1（错误类型：调用顺序）——这一行要挪到下面标 ↓ 的位置

show_temp

msg=$(make_greeting "Bob")   # BUG 4（错误类型：命令替换）——想把函数输出存进 msg
echo "${msg}"

echo "total = ${total}"
