#!/usr/bin/env bash
# ============================================================
# 练习 1：用 docker run 启动一个后台 Web 容器
# ------------------------------------------------------------
# 要求（全部满足，check.sh 才会打 ✓）：
#   1. 镜像写死版本：nginx:1.27-alpine（不许用 nginx 或 nginx:latest）
#   2. 后台运行（不能占住终端）
#   3. 容器名：drill-web
#   4. 把本机 8080 端口映射到容器的 80 端口
#   5. 脚本可以重复运行：第二次运行不能报 "name is already in use"
#      （下面已经给了"先删旧容器"的代码，读懂它，不要删）
#   6. 不要用 -it（脚本没有终端，-it 会直接报错）
#   7. 必须使用下面定义的两个变量，变量引用要加双引号
#
# 运行：bash ex1_run.sh
# 成功后浏览器打开 http://localhost:8080 能看到 "Welcome to nginx!"
# ============================================================
set -euo pipefail

readonly CONTAINER_NAME="drill-web"
readonly IMAGE="nginx:1.27-alpine"


# 如果同名容器已存在（不管在运行还是已停止），先强制删除，保证脚本可重复运行。
# 为什么不写成 `docker rm -f drill-web || true`？见 README 第 2.9 节。
if docker container inspect "$CONTAINER_NAME" >/dev/null 2>&1; then
  docker rm -f "$CONTAINER_NAME" >/dev/null
fi

# TODO: 写一条 docker run 命令，满足上面的要求 1–4、6、7。
#       docker run 成功后会打印一长串容器 ID，这是正常的。
docker run -d --name $CONTAINER_NAME --publish 127.0.0.1:8080:80 $IMAGE

echo "已启动 ${CONTAINER_NAME} → http://localhost:8080"
