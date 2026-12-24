#!/usr/bin/env bash
# 照抄即可：一个同时往 stdout 和 stderr 写东西的「吵闹」程序，专门用来练习重定向。
# 不用改它，也不用看懂 >&2（CI/CD 第 3 课讲过：把这一行写到 stderr）。
echo "stdout: 第 1 行正常输出"
echo "stderr: 警告，磁盘快满了" >&2
echo "stdout: 第 2 行正常输出"
