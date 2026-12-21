#!/usr/bin/env bash
# 照抄即可：管理本课的练习用「服务器」容器。
# 用法：
#   ./lab.sh up     删掉旧的、起一个干净的 ubuntu:24.04 容器 day17-web
#   ./lab.sh down   删掉 day17-web
set -euo pipefail

NAME="day17-web"
IMAGE="ubuntu:24.04"

case "${1:-}" in
  up)
    # 容器可能不存在，所以 rm 失败是正常的，忽略即可
    docker rm -f "$NAME" >/dev/null 2>&1 || true
    docker run -d --name "$NAME" "$IMAGE" sleep infinity >/dev/null
    # Ansible 的模块是 Python 写的，目标机必须有 python3。
    # 顺便 apt-get update，让 package 模块有软件包索引可用。
    echo "正在给 $NAME 安装 python3（约 20–60 秒）..."
    docker exec "$NAME" bash -c \
      'apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq python3 >/dev/null'
    echo "✓ $NAME 已就绪"
    ;;
  down)
    docker rm -f "$NAME" >/dev/null 2>&1 || true
    echo "✓ 已删除 $NAME"
    ;;
  *)
    echo "用法: $0 up|down" >&2
    exit 2
    ;;
esac
