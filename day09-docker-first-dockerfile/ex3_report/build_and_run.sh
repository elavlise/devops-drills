#!/usr/bin/env bash
# 练习 3（小实战）第二部分：一键构建并运行的脚本
#
# 运行方式（在 day09-docker-first-dockerfile 目录下）：
#   bash ex3_report/build_and_run.sh
set -euo pipefail

# 切换到脚本自己所在的目录，这样从哪里运行都能找到 Dockerfile。照抄即可，已经写好。
cd "$(dirname "$0")"

# TODO 6：定义变量 IMAGE，值是 day09-report:1.0
IMAGE="day09-report:1.0"

# TODO 7：用当前目录构建镜像，镜像名用上面的变量（变量记得加双引号）
docker build -t "$IMAGE" ./

# TODO 8：用 if 判断容器运行是否成功（README 第 7 节有同样结构的例子）
#   - 运行容器，跑完自动删除
#   - 成功：打印「运行成功」
#   - 失败：把「运行失败」打印到标准错误，并以退出码 1 结束
if docker run --rm "$IMAGE"; then
    echo "运行成功"
else
    echo "运行失败" >&2
    exit 1
fi
