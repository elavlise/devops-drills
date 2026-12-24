#!/usr/bin/env bash
# Day 19 · 练习 3（小实战）· 访问日志报告
#
# 场景：老板问「昨天网站谁访问最多？有多少 5xx？有人在扫后台吗？」
#       你要用一条条管道从 nginx 访问日志里算出答案，屏幕看一份、同时存一份到文件。
#
# 日志格式（用空格分隔，数第几列就是第几个字段）：
#   10.0.0.5 - - [24/Dec/2026:08:00:00 +0800] "GET /index.html HTTP/1.1" 200 512
#   第1列=IP                                       第7列=路径            第9列=状态码
#
# 要求（参考 README 第 6–9 节）：
#   TODO 1：把日志的总行数（= 总请求数）存进变量 total。只要数字，不要文件名。
#   TODO 2：把 5xx 错误数存进变量 errors_5xx：取第 9 列，数出以 5 开头的行有几行。
#   TODO 3：一条管道：取第 1 列 → 排序 → 去重并计数 → 按次数从大到小 → 只要前 3 行
#   TODO 4：一条管道：找出状态码是 404 的行 → 取第 7 列 → 排序并去重
#           提示：grep ' 404 ' 能匹配「前后都有空格的 404」
#   TODO 5（跳一跳）：在 { } 块的右花括号后面补上一段，让整块输出【同时】显示在屏幕上、
#                     并覆盖写入 "$report" 文件
#
# 验收：
#   - 屏幕输出和 out/report.txt 内容完全一样
#   - 不能写死数字：检查器会换一份完全不同的日志再跑一遍
#   - shellcheck 零警告（注意 README 第 10 节列出的会被报的写法）
#
# 检查：bash day19-linux-pipes-redirection/check.sh

set -euo pipefail
cd "$(dirname "$0")" # 照抄即可

# 照抄即可（Shell 第 4 课详讲）：第 1 个参数是日志路径，不传就用 data/access.log
log="${1:-data/access.log}"
report="out/report.txt"
mkdir -p out

# TODO 1
total=$(wc -l < "$log")
# TODO 2
errors_5xx=$(cut -d' ' -f9 "$log" | grep -c '^5')
{
  echo "== 访问日志报告 =="
  echo "总请求数: $total"
  echo "5xx 错误数: $errors_5xx"
  echo "Top 3 IP:"
  # TODO 3
  #   TODO 3：一条管道：取第 1 列 → 排序 → 去重并计数 → 按次数从大到小 → 只要前 3 行
  cut -d' ' -f1 "$log" | sort | uniq -c | sort -rn | head -n 3
  echo "404 路径:"
  # TODO 4
  # #   TODO 4：一条管道：找出状态码是 404 的行 → 取第 7 列 → 排序并去重
  #           提示：grep ' 404 ' 能匹配「前后都有空格的 404」
  grep ' 404 ' "$log" | cut -d' ' -f7 | sort -u

} | tee "$report"
# TODO 5：在这一行的 } 后面补在 { } 块的右花括号后面补上一段，让整块输出【同时】显示在屏幕上、
#                     并覆盖写入 "$report" 文件
