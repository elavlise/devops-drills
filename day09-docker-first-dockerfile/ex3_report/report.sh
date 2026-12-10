#!/usr/bin/env bash
# 这个文件已经写好，不用改。
# 它用 jq（处理 JSON 的命令行工具）读取当前目录的 services.json，列出启用的服务。
set -euo pipefail

echo "== 启用的服务 =="
jq -r '.[] | select(.enabled) | "\(.name) \(.port)"' services.json
