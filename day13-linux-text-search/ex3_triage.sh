#!/usr/bin/env bash
# =====================================================================
# 练习 3：小实战 —— 日志快速摘要 + 告警级别（骨架已给，填 TODO）
#
# 场景：值班时收到告警，你要一个脚本，一跑就告诉你：
#       日志多少行、多少 ERROR、多少 WARN、最后一条 ERROR 是什么，
#       并且用「退出码」表达严重程度，方便以后接到监控系统里。
#
# 期望输出（对 data/app.log）：
#   == 日志摘要: data/app.log ==
#   总行数: 30
#   ERROR 行数: 6
#   WARN 行数: 5
#   最后一条 ERROR: 2026-12-15T09:16:20Z ERROR [disk] write failed: no space left on device
#   结论: CRITICAL
#
# 告警级别规则（这是监控系统 Nagios 的通用约定，面试会问）：
#   ERROR 行数 = 0        → 打印 "结论: OK"        → 退出码 0
#   ERROR 行数 = 1 或 2   → 打印 "结论: WARNING"   → 退出码 1
#   ERROR 行数 >= 3       → 打印 "结论: CRITICAL"  → 退出码 2
#
# 注意：check.sh 还会用另外两份「隐藏日志」测试你的脚本
#       （一份只有 1 条 ERROR，一份 0 条 ERROR、0 条 WARN），
#       所以不能把数字写死，必须用命令算；0 条匹配时脚本也不能中途崩掉。
#       0 条 ERROR 时，「最后一条 ERROR」那行要打印：最后一条 ERROR: 无
#
# 运行：bash ex3_triage.sh ; echo "退出码: $?"
# =====================================================================
set -euo pipefail

# 照抄即可：如果设置了环境变量 LOG_FILE 就用它，否则用 data/app.log
# （${变量:-默认值} 这种写法，Shell 第 4 课详讲；check.sh 靠它换隐藏日志）
LOG="${LOG_FILE:-data/app.log}"

echo "== 日志摘要: ${LOG} =="

# TODO 1: 把 -1 换成命令替换 $(...)，算出 "${LOG}" 的总行数（只要数字）
total=$(wc -l < "${LOG}")

# TODO 2: 把 -1 换成命令替换，算出包含 ERROR 的行数
#         注意：没有匹配时 grep -c 会输出 0 但退出码是 1，要防止 set -e 让脚本退出
errors=$(grep -c 'ERROR' "${LOG}" || true)

# TODO 3: 同理，算出包含 WARN 的行数
warns=$(grep -c 'WARN' "${LOG}" || true)

echo "总行数: ${total}"
echo "ERROR 行数: ${errors}"
echo "WARN 行数: ${warns}"

if [[ "${errors}" -eq 0 ]]; then
  # TODO 4a: 没有 ERROR 时，把 last_error 设成：无
  last_error="无"
else
  # TODO 4b: 用 grep 找出所有 ERROR 行，再用管道 | 交给 tail，只留最后 1 行
  last_error=$(grep 'ERROR' "${LOG}" | tail -n 1 )
fi
echo "最后一条 ERROR: ${last_error}"

# TODO 5: 按文件顶部的「告警级别规则」，用 if / elif / else 打印结论并 exit 对应的退出码
#   提示结构：
#     如果 errors 大于等于 3   → echo "结论: CRITICAL"，exit 2
#     否则如果 errors 大于等于 1 → echo "结论: WARNING"，exit 1
#     否则                       → echo "结论: OK"，exit 0
#   （先判断大的，再判断小的，顺序反了会出错——想想为什么）
if [[ "${errors}" -ge 3 ]]; then
    echo "结论: CRITICAL"
    exit 2
elif [[ "${errors}" -ge 1 ]]; then
    echo "结论: WARNING"
    exit 1
else
    echo "结论: OK"
    exit 0
fi
