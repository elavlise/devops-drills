#!/usr/bin/env bash
# 练习 2：改错 —— 带行号打印 YAML 配置文件（类似 cat -n），空行不打印
#
# 运行：bash ex2_fix.sh
# 期望输出（一字不差，注意缩进和反斜杠都必须原样保留）：
#   1| app:
#   2|   name: web
#   3|   log_path: C:\data\logs
#   5| # replicas
#   6| replicas: 3
#   total: 6 lines, 5 printed
#
# 第 4 行是空行：行号照样要算（所以下一行是 5），但不打印。
# 下面一共 4 处错误，每处上方都有 BUG 注释标明位置和错误类型。
# 只改有 BUG 标记的那一行，其他行不用动。改完运行 ./check.sh
# 检查器还会换一份 YAML 再跑一次，写死输出过不了。

set -euo pipefail
cd "$(dirname "$0")"  # 照抄即可：切到脚本所在目录，保证相对路径 data/ 能找到

file="data/config.yaml"
n=0
printed=0

# BUG 1（read 的写法不安全）：这样读会吃掉行首空格（YAML 缩进没了）
#        和反斜杠（C:\data\logs 会变成 C:datalogs）
while IFS= read -r line; do
  # BUG 2（set -e 下的算术陷阱）：n 从 0 开始时，这一行会让整个脚本当场退出
  n=$((n+1))
  # BUG 3（break / continue 用错）：本意是「跳过这个空行，继续读下一行」，
  #        现在写的却是「遇到空行就结束整个循环」
  if [[ -z "$line" ]]; then
    continue
  fi
  printf '%d| %s\n' "$n" "$line"
  printed=$((printed + 1))
# BUG 4（缺少输入重定向符号）：done 后面要告诉 while 循环从哪个文件读
done < "$file"

printf 'total: %d lines, %d printed\n' "$n" "$printed"
