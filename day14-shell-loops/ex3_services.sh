#!/usr/bin/env bash
# 练习 3：读 CSV，生成服务开关报告（骨架已给，在 TODO 处手写约 10–15 行）
#
# 运行：bash ex3_services.sh
#
# 输入文件 data/services.csv，每行格式：name,port,state
#   - 第一行是表头 name,port,state            → 跳过
#   - 以 # 开头的行是被注释掉的服务             → 跳过（它里面也有逗号，别被骗）
#   - 空行                                     → 跳过
#   - state 等于 yes 表示启用，其他值都算未启用
#
# 期望输出（一字不差）：
#   [ON ] web:8080
#   [OFF] api
#   [ON ] worker:7000
#   [OFF] cache
#   enabled: 2/4
#
# total 只统计真正的服务行（不含表头、注释、空行），所以是 4 不是 7。
#
# 要求：
#   - 必须用 while + IFS=',' + read -r 逐行读，一次切出 3 个字段
#   - 计数用 x=$((x + 1))，不要用 ((x++))
#   - 用下面 TODO 里给的 printf 格式输出
#   - 检查器还会换一份 CSV 再跑一次，写死输出过不了

set -euo pipefail
cd "$(dirname "$0")"  # 照抄即可：切到脚本所在目录，保证相对路径 data/ 能找到

input="data/services.csv"
total=0
enabled=0

# TODO 1：写 while 循环的第一行：IFS=',' 加 read -r，读进 3 个变量 name port state
while IFS=',' read -r name port state; do
  # TODO 2：如果 name 为空、或 name 等于 "name"（表头）、或 name 以 # 开头 → continue
  #         提示：一个 if，三个条件写在同一个 [[ ]] 里，用 || 连接；
  #               「以 # 开头」写成  "$name" == "#"*
  if [[ "${name}" == "" || "${name}" == "name" || "${name}" == "#"*  ]]; then

  # TODO 3：total 加 1
    continue
  fi
  total=$((total+1))
  # TODO 4：如果 state 等于 yes：
  #           printf '[ON ] %s:%s\n' "$name" "$port"
  #           然后 enabled 加 1
  #         否则：
  #           printf '[OFF] %s\n' "$name"
  if [[ "$state" == "yes" ]]; then
      printf '[ON ] %s:%s\n' "$name" "$port"
      enabled=$((enabled+1))
  else
      printf '[OFF] %s\n' "$name"
  fi
# TODO 5：写 done，并用 < 把 "$input" 喂给整个循环
done < "$input"
printf 'enabled: %d/%d\n' "$enabled" "$total"
