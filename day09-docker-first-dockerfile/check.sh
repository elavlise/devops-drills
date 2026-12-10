#!/usr/bin/env bash
# Day 9 自动检查：真实执行 docker build / docker run，逐题打印 ✓ / ✗
# 用法：bash check.sh        检查全部
#       bash check.sh 1      只检查第 1 题（可选 1 / 2 / 3）
# 兼容 macOS 自带的 bash 3.2
set -euo pipefail
cd "$(dirname "$0")"

WHICH="${1:-all}"
case "$WHICH" in
  all | 1 | 2 | 3) ;;
  *)
    echo "用法：bash check.sh [1|2|3]" >&2
    exit 2
    ;;
esac

PASSED=0
TOTAL=0
WEB="day09-check-web-$$"
TMP="$(mktemp -d)"

cleanup() {
  docker rm -f "$WEB" >/dev/null 2>&1 || true
  docker image rm -f day09-check-1 day09-check-2 day09-check-3 >/dev/null 2>&1 || true
  rm -rf "$TMP"
}

# ---------- 工具检查 ----------
if ! command -v docker >/dev/null 2>&1; then
  echo "缺少 docker。安装：brew install --cask docker，然后打开 Docker Desktop" >&2
  exit 2
fi
if ! command -v curl >/dev/null 2>&1; then
  echo "缺少 curl。安装：brew install curl" >&2
  exit 2
fi
if ! docker info >/dev/null 2>&1; then
  echo "docker 命令存在，但连不上 Docker 引擎。先打开 Docker Desktop，等它启动完再运行" >&2
  exit 2
fi
trap cleanup EXIT

# ---------- 小工具 ----------
bad() {
  echo "   ✗ $1"
}

# 去掉注释和空行，并把用 \ 续行的多行指令拼成一行，方便逐条检查
flatten() {
  grep -v '^[[:space:]]*#' "$1" | awk '
    /^[[:space:]]*$/ { next }
    /\\[[:space:]]*$/ { sub(/\\[[:space:]]*$/, ""); printf "%s ", $0; next }
    { print }
  ' || true
}

# has <文件> <正则>：展平后的 Dockerfile 里有没有匹配的指令
has() {
  flatten "$1" >"$TMP/flat"
  grep -Eiq -- "$2" "$TMP/flat"
}

# build <目录> <镜像名>：构建；失败时打印日志末尾
build() {
  echo "   … 正在构建 ${1}（第一次要下载基础镜像，可能要几分钟）"
  if docker build --progress=plain -t "$2" "$1" >"$TMP/build.log" 2>&1; then
    return 0
  fi
  bad "docker build 失败。日志最后 15 行："
  tail -n 15 "$TMP/build.log" | while IFS= read -r line; do echo "       $line"; done
  if grep -Eq 'Abort\.|Do you want to continue' "$TMP/build.log"; then
    echo "     提示：apt-get install 在等人确认，构建时没人能按 y。加上自动确认的参数"
  elif grep -q 'Unable to locate package' "$TMP/build.log"; then
    echo "     提示：找不到软件包。检查包名，以及安装前有没有先 apt-get update"
  elif grep -q 'unknown instruction' "$TMP/build.log"; then
    echo "     提示：有一行的开头不是合法指令。检查拼写，以及上一行是不是漏了续行的 \\"
  elif grep -q 'mkdir: ' "$TMP/build.log"; then
    echo "     提示：mkdir 失败，多半是父目录还不存在。想想哪个参数能连父目录一起创建"
  elif grep -q 'failed to calculate checksum' "$TMP/build.log"; then
    echo "     提示：COPY 找不到源文件。源路径要相对于 $1/ 这个目录来写，不要再带上 $1/"
  elif grep -q 'exit code: 127' "$TMP/build.log"; then
    echo "     提示：RUN 里有命令找不到，检查命令拼写"
  elif grep -Eq 'failed to resolve|failed to do request|TLS handshake|i/o timeout' "$TMP/build.log"; then
    echo "     提示：下载基础镜像失败，检查 FROM 的镜像名和 tag，以及网络"
  fi
  return 1
}

cmd_of() {
  docker image inspect --format '{{json .Config.Cmd}}' "$1"
}

# 可选的规范建议：只提示，不影响是否通过
advise_dockerfile() {
  command -v hadolint >/dev/null 2>&1 || return 0
  # DL3008 要求给 apt 包写死版本号，今天不要求，所以忽略
  if ! hadolint --ignore DL3008 "$1" >"$TMP/lint" 2>&1; then
    echo "   ℹ hadolint 的建议（不影响通过）："
    while IFS= read -r line; do echo "       $line"; done <"$TMP/lint"
  fi
}

# ---------- 练习 1 ----------
check_1() {
  local f="ex1_hello/Dockerfile" ok=0 cmd out
  if ! has "$f" '^[[:space:]]*FROM[[:space:]]+ubuntu:24\.04[[:space:]]*$'; then
    bad "TODO 1：没有找到 ubuntu 24.04 的 FROM。格式是 FROM 镜像名:版本"
    return 1
  fi
  build ex1_hello day09-check-1 || return 1

  if ! docker run --rm day09-check-1 test -d /app/logs; then
    bad "TODO 2：镜像里没有 /app/logs 目录。用 RUN 执行创建目录的命令"
    ok=1
  fi
  if ! docker run --rm day09-check-1 test -f /app/hello.sh; then
    bad "TODO 3：镜像里没有 /app/hello.sh。检查 COPY 的目标路径"
    ok=1
  fi
  cmd="$(cmd_of day09-check-1)"
  case "$cmd" in
    '["bash","/app/hello.sh"]' | '["/bin/bash","/app/hello.sh"]' | '["/usr/bin/bash","/app/hello.sh"]') ;;
    '["/bin/bash"]')
      bad "TODO 4：你没有写 CMD，现在用的还是 ubuntu 自带的默认命令 bash"
      ok=1
      ;;
    '["/bin/sh","-c"'*)
      bad "TODO 4：CMD 没有被当成 JSON 数组。要用方括号，每个词各自加双引号，用逗号隔开"
      ok=1
      ;;
    *)
      bad "TODO 4：CMD 现在是 ${cmd}，应该是两个元素：bash 和 /app/hello.sh"
      ok=1
      ;;
  esac
  [[ "$ok" -eq 0 ]] || return 1

  if ! out="$(docker run --rm day09-check-1 2>&1)"; then
    bad "容器运行失败，输出是：$out"
    return 1
  fi
  if [[ "$out" != $'Hello from Day 9\n日志目录已就绪' ]]; then
    bad "输出和期望不一致（hello.sh 不需要改），实际输出：$out"
    return 1
  fi
  advise_dockerfile "$f"
}

# ---------- 练习 2 ----------
check_2() {
  local f="ex2_website/Dockerfile" ok=0 cmd addr body i ready=0
  if ! has "$f" '^[[:space:]]*FROM[[:space:]]+nginx:1\.30-alpine[[:space:]]*$'; then
    bad "错误 1：FROM 应该固定为 nginx 的 1.30-alpine 这个 tag"
    ok=1
  fi
  if has "$f" '^[[:space:]]*RUN.*daemon off'; then
    bad "错误 4：启动 nginx 不能用 RUN，否则构建会一直卡住不结束。这一行的指令名本来是对的"
    return 1
  fi
  if has "$f" '^[[:space:]]*COPY.*/var/www/html'; then
    bad "错误 2：COPY 的目标还是 /var/www/html/，nginx 官方镜像不从这里读网页"
    ok=1
  fi
  if has "$f" '^[[:space:]]*CMD.*version\.txt'; then
    bad "错误 3：生成 version.txt 还在用 CMD。一个 Dockerfile 只有最后一条 CMD 生效，这条根本不会执行"
    ok=1
  fi
  if has "$f" "^[[:space:]]*CMD.*'"; then
    bad "错误 4：CMD 里还有单引号。JSON 只认双引号"
    ok=1
  fi
  [[ "$ok" -eq 0 ]] || return 1

  build ex2_website day09-check-2 || return 1

  cmd="$(cmd_of day09-check-2)"
  if [[ "$cmd" != '["nginx","-g","daemon off;"]' ]]; then
    bad "错误 4：CMD 现在是 ${cmd}，应该是三个元素：nginx、-g、daemon off;（分号要保留）"
    return 1
  fi

  # 让 Docker 自己挑一个空闲端口，避免和你电脑上的 8080 冲突
  if ! docker run -d --name "$WEB" -p 127.0.0.1::80 day09-check-2 >/dev/null; then
    bad "容器启动失败，看上面 docker 的报错"
    return 1
  fi
  addr="$(docker port "$WEB" 80 2>/dev/null | head -n 1 || true)"
  if [[ -z "$addr" ]]; then
    bad "容器一启动就退出了，日志：$(docker logs "$WEB" 2>&1 | tail -n 5)"
    return 1
  fi
  for i in 1 2 3 4 5 6 7 8 9 10; do
    if curl -sS --noproxy '*' --max-time 3 -o /dev/null "http://$addr/" 2>/dev/null; then
      ready="$i"
      break
    fi
    sleep 1
  done
  if [[ "$ready" -eq 0 ]]; then
    bad "等了 10 秒 nginx 还没有响应，日志：$(docker logs "$WEB" 2>&1 | tail -n 5)"
    return 1
  fi

  body="$(curl -sS --noproxy '*' --max-time 3 "http://$addr/" || true)"
  if [[ "$body" == *"Welcome to nginx"* ]]; then
    bad "错误 2：首页还是 nginx 自带的欢迎页，说明网页没有复制到 nginx 读取的目录"
    ok=1
  elif [[ "$body" != *"day09-site-ok"* ]]; then
    bad "错误 2：首页里没有 day09-site-ok。检查 COPY 的源是 site/，目标是 nginx 的网页目录"
    ok=1
  fi
  body="$(curl -sS --noproxy '*' --max-time 3 "http://$addr/version.txt" || true)"
  if [[ "$body" != "version=1.0" ]]; then
    bad "错误 3：/version.txt 的内容不是 version=1.0。检查这条指令是不是在构建时执行的"
    ok=1
  fi
  docker rm -f "$WEB" >/dev/null 2>&1 || true
  [[ "$ok" -eq 0 ]] || return 1
  advise_dockerfile "$f"
}

# ---------- 练习 3 ----------
check_3() {
  local f="ex3_report/Dockerfile" s="ex3_report/build_and_run.sh" ok=0 cmd out
  local want=$'== 启用的服务 ==\nweb 80\napi 8080'

  if ! has "$f" '^[[:space:]]*FROM[[:space:]]+ubuntu:24\.04[[:space:]]*$'; then
    bad "TODO 1：没有找到 ubuntu 24.04 的 FROM"
    return 1
  fi
  if ! has "$f" '^[[:space:]]*RUN.*install.*jq'; then
    bad "TODO 2：没有找到安装 jq 的 RUN。如果已经写了多行，检查是不是有一行末尾漏了续行的 \\"
    return 1
  fi
  if ! has "$f" '^[[:space:]]*RUN.*apt-get[[:space:]]+update.*&&.*install.*jq'; then
    bad "TODO 2：apt-get update 和 install 要在同一条 RUN 里，用 && 连接"
    ok=1
  fi
  if ! has "$f" '^[[:space:]]*RUN.*install.*[[:space:]](-y|--yes|-[a-z]*y[a-z]*)([[:space:]]|$)' &&
    ! has "$f" '^[[:space:]]*RUN.*apt-get[[:space:]]+-y.*install'; then
    bad "TODO 2：安装时没有加自动确认的参数，构建会中断"
    ok=1
  fi
  if ! has "$f" '^[[:space:]]*RUN.*--no-install-recommends'; then
    bad "TODO 2：没有加「不装推荐软件包」的参数，README 第 3 节有"
    ok=1
  fi
  if ! has "$f" '^[[:space:]]*RUN.*install.*jq.*&&.*rm[[:space:]]+-[rf]+[[:space:]]+/var/lib/apt/lists'; then
    bad "TODO 2：安装后要在同一条 RUN 里清理 /var/lib/apt/lists/ 下的内容"
    ok=1
  fi
  [[ "$ok" -eq 0 ]] || return 1

  build ex3_report day09-check-3 || return 1

  if [[ "$(docker image inspect --format '{{.Config.WorkingDir}}' day09-check-3)" != "/app" ]]; then
    bad "TODO 3：工作目录不是 /app。用 WORKDIR 设置（RUN cd /app 不会保留到下一条指令）"
    ok=1
  fi
  if ! docker run --rm day09-check-3 test -f /app/report.sh ||
    ! docker run --rm day09-check-3 test -f /app/services.json; then
    bad "TODO 4：/app 下缺少 report.sh 或 services.json。一条 COPY 可以写多个源文件，目标写 ./"
    ok=1
  fi
  cmd="$(cmd_of day09-check-3)"
  case "$cmd" in
    '["bash","report.sh"]' | '["bash","./report.sh"]' | '["bash","/app/report.sh"]') ;;
    '["/bin/bash","report.sh"]' | '["/bin/bash","./report.sh"]' | '["/bin/bash","/app/report.sh"]') ;;
    '["/bin/bash"]')
      bad "TODO 5：你没有写 CMD，现在用的是 ubuntu 自带的默认命令"
      ok=1
      ;;
    *)
      bad "TODO 5：CMD 现在是 ${cmd}，应该是 JSON 数组，两个元素：bash 和 report.sh"
      ok=1
      ;;
  esac
  [[ "$ok" -eq 0 ]] || return 1

  if ! out="$(docker run --rm day09-check-3 2>&1)" || [[ "$out" != "$want" ]]; then
    bad "容器的输出和期望不一致，实际输出：$out"
    return 1
  fi
  echo "   … Dockerfile 部分通过，继续检查 build_and_run.sh"

  if ! bash -n "$s" 2>"$TMP/syntax"; then
    bad "build_and_run.sh 有语法错误：$(cat "$TMP/syntax")"
    return 1
  fi
  if ! grep -Eq "^[[:space:]]*(readonly[[:space:]]+)?IMAGE=[\"']?day09-report:1\.0[\"']?[[:space:]]*$" "$s"; then
    bad "TODO 6：没有找到变量 IMAGE，值应该是 day09-report:1.0（等号两边不能有空格）"
    return 1
  fi
  if ! grep -v '^[[:space:]]*#' "$s" | grep -Eq 'docker (image )?build'; then
    bad "TODO 7：脚本里没有 docker build"
    return 1
  fi
  if ! grep -v '^[[:space:]]*#' "$s" | grep -Eq 'docker (container )?run.*--rm'; then
    bad "TODO 8：脚本里没有带 --rm 的 docker run"
    return 1
  fi

  docker image rm -f day09-report:1.0 >/dev/null 2>&1 || true
  if ! out="$(bash "$s" 2>"$TMP/err")"; then
    bad "build_and_run.sh 运行失败，错误输出的最后几行："
    tail -n 8 "$TMP/err" | while IFS= read -r line; do echo "       $line"; done
    echo "     提示：确认 docker build 的 -t 和 docker run 用的是同一个 \"\$IMAGE\"，build 最后有一个点"
    return 1
  fi
  if ! docker image inspect day09-report:1.0 >/dev/null 2>&1; then
    bad "TODO 7：脚本跑完后没有 day09-report:1.0 这个镜像。检查 -t 后面是不是用了 \"\$IMAGE\""
    return 1
  fi
  if [[ "$out" != *"$want"* ]]; then
    bad "TODO 8：脚本的输出里没有服务清单。docker run 的输出不要丢弃"
    return 1
  fi
  if [[ "$out" != *"运行成功"* ]]; then
    bad "TODO 8：容器运行成功后，要打印「运行成功」"
    return 1
  fi

  # 用一个假的 docker 模拟「构建成功、运行失败」，检查失败分支
  mkdir -p "$TMP/fake"
  cat >"$TMP/fake/docker" <<'FAKE'
#!/bin/sh
case "$*" in
  *build*) exit 0 ;;
  *) exit 7 ;;
esac
FAKE
  chmod +x "$TMP/fake/docker"
  local code=0
  PATH="$TMP/fake:$PATH" bash "$s" >"$TMP/out" 2>"$TMP/err" || code=$?
  if [[ "$code" -eq 0 ]]; then
    bad "TODO 8：容器运行失败时，脚本的退出码仍然是 0。失败分支里要 exit 1"
    return 1
  fi
  if grep -q "运行成功" "$TMP/out"; then
    bad "TODO 8：容器运行失败时，脚本还是打印了「运行成功」。这句要放在 if 的成功分支里"
    return 1
  fi
  if ! grep -q "运行失败" "$TMP/err"; then
    bad "TODO 8：容器运行失败时，没有把「运行失败」打印到标准错误。用 if / else，echo 后面加 >&2"
    return 1
  fi
  if [[ "$code" -ne 1 ]]; then
    bad "TODO 8：失败时的退出码是 ${code}，要求是 1"
    return 1
  fi

  advise_dockerfile "$f"
  if command -v shellcheck >/dev/null 2>&1 && ! shellcheck "$s" >"$TMP/lint" 2>&1; then
    echo "   ℹ shellcheck 的建议（不影响通过）："
    while IFS= read -r line; do echo "       $line"; done <"$TMP/lint"
  fi
}

# ---------- 执行 ----------
run_check() {
  local n="$1" title="$2"
  [[ "$WHICH" == "all" || "$WHICH" == "$n" ]] || return 0
  TOTAL=$((TOTAL + 1))
  echo "练习 ${n}：$title"
  if "check_$n"; then
    PASSED=$((PASSED + 1))
    echo "✓ 练习 $n 通过"
  else
    echo "✗ 练习 $n 未通过"
  fi
  echo
}

run_check 1 "第一个 Dockerfile"
run_check 2 "修好网站镜像"
run_check 3 "服务清单工具镜像"

echo "结果：$PASSED/$TOTAL 通过"
[[ "$PASSED" -eq "$TOTAL" ]]
