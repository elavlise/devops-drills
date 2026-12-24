#!/usr/bin/env bash
# Day 19 · 练习 2（改错）
#
# 这个脚本有 4 处错误，每处上方都有 BUG 注释，标明了错误类型。把它们全部改对。
# 不要删除任何一步，也不要改变每一步想做的事。
#
# 修好后，运行它屏幕上（stdout）应该依次出现：
#   data/app.log 里的 3 条 ERROR 行（排好序）
#   start
#   done
# 并且 stderr 什么都没有；out/ 下的文件内容见每个 BUG 的说明。
#
# 提示：BUG 2 的错误写法会在目录里留下一个叫 sort 的垃圾文件，改好后把它删掉（rm sort）。
#
# 检查：bash day19-linux-pipes-redirection/check.sh

set -euo pipefail
cd "$(dirname "$0")" # 照抄即可
mkdir -p out

# BUG 1（覆盖 vs 追加）：out/report.txt 应该先是 ERROR 行、后面接着 WARN 行，现在却只剩 WARN 行。
grep ERROR data/app.log > out/report.txt
grep WARN data/app.log >> out/report.txt

# BUG 2（管道 vs 重定向）：想把 ERROR 行排好序打印到屏幕，结果什么都没打印，还多了个叫 sort 的文件。
grep ERROR data/app.log | sort

# BUG 3（重定向顺序）：想把 noisy.sh 的 stdout 和 stderr 都写进 out/all.txt，但 stderr 还是漏到了屏幕上。
bash data/noisy.sh  > out/all.txt 2>&1

# BUG 4（tee 覆盖）：out/run.log 应该有两行（start 和 done），现在只剩 done。
echo "start" | tee out/run.log
echo "done" | tee -a out/run.log
