#!/usr/bin/env bash
# 练习 1：循环填空（每个 TODO 写 1–2 行）
#
# 运行：bash ex1_for.sh
# 期望输出（一字不差）：
#   deploy -> dev
#   deploy -> staging
#   deploy -> prod
#   attempt 1/3
#   attempt 2/3
#   attempt 3/3
#   log: data/logs/app.log
#   log: data/logs/db.log
#   T-3
#   T-2
#   T-1
#   liftoff
#
# 规则：
#   - 必须用循环产生输出，不准把上面的结果一行行写死（检查器会查）
#   - 计数器写成 n=$((n - 1)) 这种形式，不要用 ((n--))
#   - 改完运行 ./check.sh

set -euo pipefail
cd "$(dirname "$0")"  # 照抄即可：切到脚本所在目录，保证相对路径 data/ 能找到

# ---------- 第 1 部分：遍历固定列表 ----------
# TODO 1：写 for 循环的第一行，让变量 env 依次取 dev、staging、prod
#         （循环体和 done 已经写好了）
for env in dev staging prod; do
  printf 'deploy -> %s\n' "$env"
done

# ---------- 第 2 部分：遍历数字范围 ----------
# TODO 2：写一个完整的 for 循环（3 行）：用 {1..3} 让 i 取 1、2、3，
#         循环体用 printf 'attempt %d/3\n' "$i" 打印
for i in {1..3}; do
  printf 'attempt %d/3\n' "$i"
done
# ---------- 第 3 部分：遍历通配符匹配到的文件 ----------
# TODO 3：写 for 循环的第一行，让变量 f 依次取 data/logs/ 目录下所有 .log 结尾的文件
#         （注意 data/logs/ 里还有一个 readme.txt，它不应该出现在输出里）
for f in data/logs/*.log; do
  printf 'log: %s\n' "$f"
done

# ---------- 第 4 部分：while 倒计时 ----------
n=3
# TODO 4a：写 while 循环的第一行：只要 n 大于 0 就继续（用 [[ ... -gt ... ]]）
while [[ ${n} -gt 0 ]]; do
  printf 'T-%d\n' "$n"
  # TODO 4b：让 n 减 1（漏了这一行就是死循环，检查器 5 秒后会强制停掉它）
  n=$((n-1))
done
printf 'liftoff\n'
