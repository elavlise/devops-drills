#!/usr/bin/env bash
# 这个文件已经写好，不用改。它会被你 COPY 进镜像，由 CMD 启动。
set -euo pipefail

if [[ ! -d /app/logs ]]; then
  echo "错误：/app/logs 目录不存在，你的 RUN 没有生效" >&2
  exit 1
fi

echo "Hello from Day 9"
echo "日志目录已就绪"
