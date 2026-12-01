#!/usr/bin/env bash
# ============================================================
# 练习 3（小实战）：完整走一遍"一次性任务容器"的生命周期
# ------------------------------------------------------------
# 场景：线上要跑一个一次性任务容器（数据迁移、批处理、备份……）。
#       它跑完后，你必须拿到它的【退出码】和【全部日志】用于排查，
#       然后把容器清理掉，不在机器上留垃圾。
#
# 最终脚本输出必须"一字不差"是下面 7 行：
#   state=exited
#   exit_code=3
#   --- logs ---
#   job started
#   job failed: disk full (simulated)
#   --- end ---
#   leftover=
#
# 规则：
#   - 镜像用 alpine:3.20，任务容器名 drill-job（用下面的变量）
#   - 不许加 --rm：加了它，容器一退出就被自动删掉，你就拿不到状态和日志了
#     ——这正是本题要你亲手体会的
#   - 不许用 -it
#   - 脚本可以重复运行（check.sh 会先故意留一个同名旧容器再运行你的脚本）
#   - shellcheck 零警告
#
# 运行：bash ex3_lifecycle.sh
# ============================================================
set -euo pipefail

readonly JOB_NAME="drill-job"
readonly IMAGE="alpine:3.20"

# 第 1 步：如果同名旧容器存在，先删掉它（照抄练习 1 里给你的写法，把变量换掉）
# TODO

if docker container inspect "$JOB_NAME" >/dev/null 2>&1; then
  docker rm -f "$JOB_NAME" >/dev/null
fi
# 第 2 步：在后台启动任务容器。容器里要执行的命令（原样复制，不要改）：
#     sh -c 'echo "job started"; sleep 1; echo "job failed: disk full (simulated)" >&2; exit 3'
#   注意：docker run -d 会打印容器 ID，而本题要求输出一字不差，
#         所以要把这条命令的标准输出丢进 /dev/null（写法：命令 >/dev/null）
# TODO
docker run -d --name $JOB_NAME $IMAGE sh -c 'echo "job started"; sleep 1; echo "job failed: disk full (simulated)" >&2; exit 3' >/dev/null

# 第 3 步：等容器跑完。docker wait <容器> 会一直等到容器退出，然后打印它的退出码。
#   把打印出来的退出码存进变量 exit_code。提示：变量=$(命令)
# TODO
exit_code=$(docker wait $JOB_NAME)

# 第 4 步：用 docker inspect --format '{{.State.Status}}' 取容器当前状态，存进变量 state
# TODO
state=$(docker inspect --format '{{.State.Status}}' "$JOB_NAME")

# 第 5 步：按开头要求的格式打印：state、exit_code、分隔线、全部日志、分隔线
#   日志里第 2 行是写到 stderr 的，你要同时拿到 stdout 和 stderr
# TODO
echo "state=$state"
echo "exit_code=$exit_code"
echo "--- logs ---"
docker logs "$JOB_NAME" 2>&1
echo "--- end ---"


# 第 6 步：删除容器（它已经退出了，想想还需不需要 -f），
#   然后查询还有没有名字【正好】叫 drill-job 的容器（包括已停止的），
#   把结果存进变量 leftover，打印 leftover=<结果>。删干净的话结果为空，输出就是 "leftover="
#   提示：docker ps --all --filter "name=^${JOB_NAME}\$" --format '{{.Names}}'
# TODO
#
docker rm "$JOB_NAME" >/dev/null
leftover=$(docker ps --all --filter "name=^${JOB_NAME}\$" --format '{{.Names}}')
echo "leftover=$leftover"
