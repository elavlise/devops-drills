#!/usr/bin/env bash
# ============================================================
# Day 03 · Docker 第 1 课 · 自动检查
# 用法：
#   bash check.sh        # 检查全部 3 题
#   bash check.sh 2      # 只检查第 2 题
#   bash check.sh 1 3    # 检查第 1、3 题
# 兼容 macOS 自带的 bash 3.2。
# 注意：检查结束时会删除 drill-web / drill-job / drill-check-web 三个容器。
# ============================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
cd "$SCRIPT_DIR"

readonly WEB_IMAGE="nginx:1.27-alpine"
readonly JOB_IMAGE="alpine:3.20"
readonly TEST_CONTAINERS=(drill-web drill-job drill-check-web)

if [[ -t 1 ]]; then
  readonly C_OK=$'\033[32m' C_BAD=$'\033[31m' C_DIM=$'\033[2m' C_END=$'\033[0m'
else
  readonly C_OK="" C_BAD="" C_DIM="" C_END=""
fi

ok()   { printf '  %s✓%s %s\n' "$C_OK" "$C_END" "$1"; }
bad()  { printf '  %s✗%s %s\n' "$C_BAD" "$C_END" "$1"; }
info() { printf '    %s%s%s\n' "$C_DIM" "$1" "$C_END"; }
# 把多行输出缩进后打印，方便看失败原因
show() { printf '%s\n' "$1" | sed 's/^/      │ /'; }

die() { printf '%s错误：%s%s\n' "$C_BAD" "$1" "$C_END" >&2; exit 2; }

require_tool() {
  local tool="$1" hint="$2"
  if ! command -v "$tool" >/dev/null 2>&1; then
    die "找不到 ${tool}。安装：${hint}"
  fi
}

# 只删除本课用到的测试容器；容器不存在就跳过，不吞掉其它错误
remove_container() {
  local name="$1"
  if docker container inspect "$name" >/dev/null 2>&1; then
    docker rm -f "$name" >/dev/null
  fi
}

cleanup() {
  local c
  for c in "${TEST_CONTAINERS[@]}"; do
    remove_container "$c" || true
  done
}

ensure_image() {
  local image="$1"
  if ! docker image inspect "$image" >/dev/null 2>&1; then
    info "首次运行，正在拉取 ${image} ……"
    docker pull --quiet "$image" >/dev/null || die "拉取 ${image} 失败，检查网络或 Docker 登录状态"
  fi
}

# bash -n 语法检查 + shellcheck 零警告
lint() {
  local file="$1" out
  if [[ ! -f "$file" ]]; then
    bad "找不到文件 ${file}"
    return 1
  fi
  if ! out=$(bash -n "$file" 2>&1); then
    bad "${file} 有语法错误（bash -n）："
    show "$out"
    return 1
  fi
  if ! out=$(shellcheck --shell=bash "$file" 2>&1); then
    bad "${file} 没通过 shellcheck："
    show "$out"
    return 1
  fi
  ok "${file}：bash -n 与 shellcheck 通过"
}

# 去掉注释行后，检查脚本里是否出现了某个被禁止的写法
uses_forbidden() {
  local file="$1" pattern="$2"
  grep -vE '^[[:space:]]*#' "$file" | grep -qE -- "$pattern"
}

# ------------------------------------------------------------
check_ex1() {
  local file="ex1_run.sh" out running image ports body attempt
  echo "练习 1：docker run 后台 Web 容器"
  lint "$file" || return 1

  if uses_forbidden "$file" '(^|[[:space:]])-(it|ti)([[:space:]]|$)'; then
    bad "脚本里用了 -it；脚本没有终端，删掉它"
    return 1
  fi

  # 第一次运行。stdin 接 /dev/null，模拟 CI/cron 这种没有终端的环境
  if ! out=$(bash "$file" </dev/null 2>&1); then
    bad "第 1 次运行失败："
    show "$out"
    return 1
  fi
  # 第二次运行：验证可以重复执行
  if ! out=$(bash "$file" </dev/null 2>&1); then
    bad "第 2 次运行失败（脚本必须可以重复运行）："
    show "$out"
    return 1
  fi
  ok "脚本可重复运行"

  if ! docker container inspect drill-web >/dev/null 2>&1; then
    bad "找不到名为 drill-web 的容器（--name 写对了吗？）"
    return 1
  fi

  running=$(docker inspect --format '{{.State.Running}}' drill-web)
  if [[ "$running" != "true" ]]; then
    bad "drill-web 没有处于运行状态。容器日志："
    show "$(docker logs --tail 20 drill-web 2>&1)"
    return 1
  fi
  ok "drill-web 正在运行"

  image=$(docker inspect --format '{{.Config.Image}}' drill-web)
  if [[ "$image" != "$WEB_IMAGE" ]]; then
    bad "镜像是 ${image}，要求 ${WEB_IMAGE}（tag 必须写死）"
    return 1
  fi
  ok "镜像是 ${WEB_IMAGE}"

  ports=$(docker port drill-web 80/tcp 2>/dev/null || true)
  if ! printf '%s\n' "$ports" | grep -qE ':8080$'; then
    bad "容器 80 端口没有映射到本机 8080。docker port 输出："
    show "${ports:-（空：没有做任何端口映射）}"
    return 1
  fi
  ok "端口映射：8080 → 80"

  body=""
  for attempt in 1 2 3 4 5 6 7 8 9 10; do
    if body=$(curl --fail --silent --show-error --max-time 2 http://127.0.0.1:8080/ 2>&1); then
      break
    fi
    info "等待 nginx 就绪（第 ${attempt} 次）……"
    sleep 1
  done
  if ! printf '%s\n' "$body" | grep -q 'Welcome to nginx'; then
    bad "curl http://127.0.0.1:8080/ 没拿到 nginx 欢迎页："
    show "$body"
    return 1
  fi
  ok "curl http://127.0.0.1:8080/ 返回 nginx 欢迎页"
}

# ------------------------------------------------------------
check_ex2() {
  local file="ex2_inspect.sh" out rc expected actual
  echo "练习 2：修 bug —— 容器体检脚本"
  lint "$file" || return 1

  # 1) 不给参数：退出码必须是 2，且 stderr 有内容
  rc=0
  out=$({ bash "$file" </dev/null >/dev/null; } 2>&1) || rc=$?
  if [[ "$rc" -ne 2 ]]; then
    bad "不给参数时退出码应为 2，实际是 ${rc}"
    return 1
  fi
  if [[ -z "$out" ]]; then
    bad "不给参数时应往 stderr 打印用法，实际 stderr 为空"
    return 1
  fi
  ok "不给参数：stderr 打印用法，退出码 2"

  # 2) 容器不存在：必须非 0 退出
  rc=0
  bash "$file" drill-no-such-container </dev/null >/dev/null 2>&1 || rc=$?
  if [[ "$rc" -eq 0 ]]; then
    bad "传入不存在的容器名时脚本居然返回 0，应该失败"
    return 1
  fi
  ok "容器不存在：非 0 退出"

  # 3) 用检查脚本自己起的容器测试（不是 drill-web —— 顺便验证你没把名字写死）
  #    这个容器先写一行 stdout，隔 1 秒再写一行 stderr，所以"最后一行日志"一定在 stderr 里
  #    （stdout 和 stderr 是两条独立的管道，同一瞬间写入的两行在 docker logs 里先后顺序不保证）
  remove_container drill-check-web
  docker run --detach --name drill-check-web "$JOB_IMAGE" \
    sh -c 'echo "boot: stdout line"; sleep 1; echo "boot: stderr line" >&2; exec sleep 600' >/dev/null
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    if docker logs drill-check-web 2>&1 | grep -q 'stderr line'; then
      break
    fi
    sleep 0.5
  done

  # shellcheck disable=SC2016
  expected=$(printf 'status=running\nos=%s\nlast_log=boot: stderr line' \
    "$(docker exec drill-check-web sh -c '. /etc/os-release && printf "%s\n" "$PRETTY_NAME"')")

  if ! actual=$(bash "$file" drill-check-web </dev/null 2>&1); then
    bad "bash ${file} drill-check-web 运行失败（在没有终端的环境里）："
    show "$actual"
    return 1
  fi
  if [[ "$actual" != "$expected" ]]; then
    bad "输出不对。期望（左）vs 实际（右）："
    show "$(diff <(printf '%s\n' "$expected") <(printf '%s\n' "$actual") || true)"
    return 1
  fi
  ok "无终端环境下输出完全正确（含 stderr 日志）"
  remove_container drill-check-web
}

# ------------------------------------------------------------
check_ex3() {
  local file="ex3_lifecycle.sh" expected actual run leftover
  echo "练习 3：一次性任务容器的完整生命周期"
  lint "$file" || return 1

  if uses_forbidden "$file" '(^|[[:space:]])--rm([[:space:]]|$)'; then
    bad "本题不许用 --rm（用了就拿不到退出状态和日志）"
    return 1
  fi
  if uses_forbidden "$file" '(^|[[:space:]])-(it|ti)([[:space:]]|$)'; then
    bad "脚本里用了 -it；脚本没有终端，删掉它"
    return 1
  fi

  expected='state=exited
exit_code=3
--- logs ---
job started
job failed: disk full (simulated)
--- end ---
leftover='

  # 故意先留一个同名的旧容器，验证第 1 步的清理逻辑
  remove_container drill-job
  docker create --name drill-job "$JOB_IMAGE" true >/dev/null

  for run in 1 2; do
    if ! actual=$(bash "$file" </dev/null 2>&1); then
      bad "第 ${run} 次运行失败："
      show "$actual"
      return 1
    fi
    if [[ -z "$actual" ]]; then
      bad "脚本什么都没输出——TODO 还没写？"
      return 1
    fi
    if [[ "$actual" != "$expected" ]]; then
      bad "第 ${run} 次运行输出不对。期望（左）vs 实际（右）："
      show "$(diff <(printf '%s\n' "$expected") <(printf '%s\n' "$actual") || true)"
      return 1
    fi
  done
  ok "连续运行 2 次（含已存在旧容器的情况）输出都完全正确"

  leftover=$(docker ps --all --quiet --filter 'name=^drill-job$')
  if [[ -n "$leftover" ]]; then
    bad "脚本结束后 drill-job 容器还在，没有清理干净"
    return 1
  fi
  ok "运行结束后没有残留容器"
}

# ------------------------------------------------------------
main() {
  require_tool docker "brew install --cask docker（Docker Desktop）或 brew install orbstack"
  require_tool shellcheck "brew install shellcheck"
  require_tool curl "macOS 自带；如果没有：brew install curl"
  if ! docker info >/dev/null 2>&1; then
    die "连不上 Docker 守护进程。先打开 Docker Desktop 或 OrbStack，等它完全启动后再运行"
  fi

  if [[ $# -eq 0 ]]; then
    set -- 1 2 3
  fi

  trap cleanup EXIT
  ensure_image "$WEB_IMAGE"
  ensure_image "$JOB_IMAGE"

  local n passed=0 total=0
  for n in "$@"; do
    case "$n" in
      1|2|3) ;;
      *) die "只有练习 1、2、3，你给的是：${n}" ;;
    esac
    total=$((total + 1))
    echo
    if "check_ex${n}"; then
      passed=$((passed + 1))
    fi
  done

  echo
  if [[ "$passed" -eq "$total" ]]; then
    printf '%s全部通过：%d/%d%s  去 git commit 吧。\n' "$C_OK" "$passed" "$total" "$C_END"
  else
    printf '%s通过 %d/%d%s  看上面 ✗ 的原因，改完再跑。\n' "$C_BAD" "$passed" "$total" "$C_END"
    exit 1
  fi
}

main "$@"
