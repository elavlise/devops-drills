#!/usr/bin/env bash

# ↑ 做完后删掉上面这一行。
#
# 练习 5（小实战）：凌晨 on-call，在陌生服务器上找到日志和配置
# ------------------------------------------------------------
# 场景：告警响了，你 ssh 进一台没见过的机器，只知道程序装在 opt/myapp/bin 下面。
# 你要：找到它的日志目录、配置目录，看看有哪些日志文件，再报出配置文件的绝对路径。
#
# check.sh 会临时搭一个「模拟服务器根目录」，并通过环境变量 DRILL_ROOT 把它的位置告诉你
# （就当 $DRILL_ROOT 是这台机器的 /）。目录结构是：
#
#   $DRILL_ROOT/
#   ├── etc/myapp/app.conf
#   ├── opt/myapp/bin/myapp
#   └── var/log/myapp/
#       ├── app.log
#       └── app.log.1
#
# 下面第一行 cd 已经帮你写好了（起点）。之后的每一步：
#   - 只能用 **相对路径**（不准再出现 DRILL_ROOT，不准 cd / 开头的路径，不准用 ~）。
#   - 禁止用 echo。
#
# 正确输出（<R> 代表 DRILL_ROOT 的真实路径）：
#   <R>/var/log/myapp
#   <R>/etc/myapp
#   <R>/var/log/myapp
#   app.log
#   app.log.1
#   <R>/etc/myapp/app.conf
# ------------------------------------------------------------
set -euo pipefail

# 起点：程序所在目录（这一行不要改）
cd "$DRILL_ROOT/opt/myapp/bin"

# TODO 1: 用相对路径进入日志目录 var/log/myapp，然后打印当前目录。
# 提示：先数清楚从 opt/myapp/bin 要往上走几级才回到「根」。
cd ../../../var/log/myapp
pwd

# TODO 2: 用相对路径从日志目录进入配置目录 etc/myapp，然后打印当前目录。
cd ../../../etc/myapp
pwd

# TODO 3: 跳回上一个目录（日志目录）。记住：这个命令自己会打印路径，别再 pwd。
cd -

# TODO 4: 列出当前目录里的文件名，一行一个。
# 提示：ls 的输出被管道/脚本捕获时本来就是一行一个，但生产脚本里要显式写出这个选项，别依赖隐式行为。
ls -1

# TODO 5: 不离开当前目录，用相对路径打印配置文件 app.conf 的 **绝对路径**。
# 提示：realpath 接收一个（相对）路径，输出它的绝对路径。
realpath ../../../etc/myapp/app.conf
