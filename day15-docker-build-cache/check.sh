#!/usr/bin/env bash
# Day 15 检查器 —— Docker 第 3 课：构建缓存与层顺序
#
# 用法：
#   ./check.sh        检查全部 3 题
#   ./check.sh 2      只检查第 2 题（1 / 2 / 3 都行）
#
# 它会真的 docker build（每题 1~3 次），在临时目录里改文件制造「代码变更」，
# 再看 BuildKit 的输出里哪些步骤是 CACHED —— 不会改动你的练习文件。
# 兼容 macOS 自带的 bash 3.2。

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ONLY="${1:-all}"

EX3_PORT=18015
EX3_CONTAINER="day15-ex3-check"

PASS=0
FAIL=0
TMP_ROOT=""
CONTAINER_STARTED=0

# shellcheck disable=SC2329  # 由下面的 trap 调用，shellcheck 认不出来
cleanup() {
  if [ "$CONTAINER_STARTED" -eq 1 ]; then
    docker rm -f "$EX3_CONTAINER" >/dev/null 2>&1 || true
  fi
  if [ -n "$TMP_ROOT" ] && [ -d "$TMP_ROOT" ]; then
    rm -rf "$TMP_ROOT"
  fi
}
trap cleanup EXIT

ok()   { printf '  ✓ %s\n' "$1"; }
bad()  { printf '  ✗ %s\n' "$1"; }
hint() { printf '      → %s\n' "$1"; }

# ---------- 工具检查 ----------
need_tool() {
  # $1=命令名 $2=安装提示
  if ! command -v "$1" >/dev/null 2>&1; then
    printf '缺少工具：%s\n安装：%s\n' "$1" "$2" >&2
    exit 2
  fi
}
need_tool docker "brew install --cask docker   （装完打开 Docker Desktop）"
need_tool curl   "brew install curl"
if ! docker info >/dev/null 2>&1; then
  printf 'Docker 引擎没在运行：请先打开 Docker Desktop，等左下角变绿再运行本脚本。\n' >&2
  exit 2
fi

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/day15-check.XXXXXX")"

# ---------- 小工具函数 ----------

# 输出某个文件里第一条匹配 $1（扩展正则，不区分大小写）的「非注释行」的行号；没有就输出空
line_of() {
  grep -n -i -E "$1" "$2" | grep -v -E '^[0-9]+:[[:space:]]*#' | head -n 1 | cut -d: -f1 || true
}

# 第 N 条 COPY 指令的行号（N 从 1 开始）
nth_copy_line() {
  grep -n -i -E '^[[:space:]]*COPY[[:space:]]' "$2" | sed -n "${1}p" | cut -d: -f1 || true
}

# 第 N 条 COPY 指令的内容
nth_copy_text() {
  grep -i -E '^[[:space:]]*COPY[[:space:]]' "$2" | sed -n "${1}p" || true
}

# 某个 RUN 步骤在 BuildKit plain 日志里的状态：CACHED / RAN / MISSING
#   $1 = 步骤关键字（正则，例如 'go build'）  $2 = 日志文件
# BuildKit 的 plain 输出长这样：
#   #8 [4/7] RUN go mod download
#   #8 CACHED
step_status() {
  local id
  id="$(grep -E "^#[0-9]+ \[[^]]*\] RUN .*$1" "$2" | head -n 1 | cut -d' ' -f1 || true)"
  if [ -z "$id" ]; then
    echo MISSING
  elif grep -q -x "$id CACHED" "$2"; then
    echo CACHED
  else
    echo RAN
  fi
}

# docker build，日志写到 $3；失败时打印最后 20 行
build_plain() {
  # $1=构建目录 $2=镜像 tag $3=日志文件
  if docker build --progress=plain -t "$2" "$1" >"$3" 2>&1; then
    return 0
  fi
  printf '      ---- docker build 最后 20 行 ----\n'
  tail -n 20 "$3" | sed 's/^/      /'
  return 1
}

# 把一个 docker history 里的尺寸字符串（如 31.5MB / 0B / 4.1kB）判断是否 >= 10MB
size_too_big() {
  local size="$1" num int
  case "$size" in
    *GB) return 0 ;;
    *MB)
      num="${size%MB}"
      int="${num%.*}"
      [ "$int" -ge 10 ] && return 0
      return 1
      ;;
    *) return 1 ;;
  esac
}

# ======================================================================
# 练习 1
# ======================================================================
check_ex1() {
  local dir="$SCRIPT_DIR/ex1-merge-run" f tag log failed=0 line size big=0 found=0
  f="$dir/Dockerfile"
  tag="devops-drills/day15-ex1:check"
  log="$TMP_ROOT/ex1.log"
  echo "练习 1：ex1-merge-run/Dockerfile"

  if [ -n "$(line_of 'apk[[:space:]]+update' "$f")" ]; then
    bad "还有 apk update"
    hint "删掉它。apk add --no-cache 会自己拉最新索引、用完不留，用不着 apk update（README 2.6 节）"
    failed=1
  fi
  line="$(grep -i -E 'apk[[:space:]]+add' "$f" | grep -v -E '^[[:space:]]*#' | head -n 1 || true)"
  if [ -z "$line" ]; then
    bad "TODO 1：没找到安装 curl 的 apk add"
    hint "写一条 RUN apk add ... curl"
    failed=1
  elif ! grep -q -- '--no-cache' <<<"$line"; then
    bad "TODO 1：apk add 没带 --no-cache，镜像里会留下 apk 索引缓存"
    hint "改成 RUN apk add --no-cache curl"
    failed=1
  fi
  [ "$failed" -eq 1 ] && return 1

  if ! build_plain "$dir" "$tag" "$log"; then
    bad "docker build 失败（看上面的日志）"
    if grep -q 'installer.bin' "$log"; then
      hint "如果是 rm: can't remove '/tmp/installer.bin'：你合并后还留着单独那条 RUN rm，删掉它"
    fi
    return 1
  fi
  ok "docker build 成功"

  if ! docker run --rm "$tag" curl --version >/dev/null 2>&1; then
    bad "镜像里 curl 跑不起来"
    hint "检查 TODO 1 那条 RUN 是不是真的装了 curl"
    return 1
  fi
  ok "镜像里 curl 能用"

  if ! docker run --rm "$tag" ls -d /opt/tool >/dev/null 2>&1; then
    bad "/opt/tool 不存在 —— 合并时把 mkdir -p /opt/tool 弄丢了"
    hint "合并后的 RUN 里要依次有：dd ... && mkdir -p /opt/tool && rm /tmp/installer.bin"
    return 1
  fi
  if docker run --rm "$tag" ls /tmp/installer.bin >/dev/null 2>&1; then
    bad "/tmp/installer.bin 还在镜像里 —— 没删安装包"
    hint "合并后的 RUN 最后要 && rm /tmp/installer.bin"
    return 1
  fi
  ok "/opt/tool 存在、安装包已删除"

  # docker history：找出跟 installer.bin 相关的层，看有没有 >= 10MB 的
  while IFS="$(printf '\t')" read -r size created; do
    case "$created" in
      *installer.bin*)
        found=1
        if size_too_big "$size"; then big=1; fi
        ;;
    esac
  done < <(docker history --no-trunc --format '{{.Size}}	{{.CreatedBy}}' "$tag")

  if [ "$found" -eq 0 ]; then
    bad "docker history 里找不到 dd 那一步 —— 你把「模拟下载」整个删掉了？"
    hint "dd 那行要保留，只是要跟 mkdir、rm 合并到同一条 RUN"
    return 1
  fi
  if [ "$big" -eq 1 ]; then
    bad "有一层里还躺着 30MB 的安装包：dd 和 rm 不在同一条 RUN 里"
    hint "后面一层的 rm 只是「标记删除」，删不掉前面层的数据。三条合成一条：RUN dd ... && mkdir -p /opt/tool && rm /tmp/installer.bin"
    hint "自己看：docker history $tag"
    return 1
  fi
  ok "docker history 里没有大于 10MB 的安装包层"
  return 0
}

# ======================================================================
# 练习 2
# ======================================================================
check_ex2() {
  local dir="$SCRIPT_DIR/ex2-fix-order" f work tag log1 log2 out
  local apk_ln copy1_ln copy1_txt copy2_ln dl_ln build_ln st
  f="$dir/Dockerfile"
  work="$TMP_ROOT/ex2"
  tag="devops-drills/day15-ex2:check"
  log1="$TMP_ROOT/ex2-1.log"
  log2="$TMP_ROOT/ex2-2.log"
  echo "练习 2：ex2-fix-order/Dockerfile"

  # ---- 静态检查：顺序 ----
  if [ -n "$(line_of 'apk[[:space:]]+update' "$f")" ]; then
    bad "错误 2 没改：还有 apk update"
    hint "删掉这一行。它单独成层会被缓存成「过期索引」，而且 --no-cache 已经会拉最新索引"
    return 1
  fi
  apk_ln="$(line_of 'apk[[:space:]]+add' "$f")"
  copy1_ln="$(nth_copy_line 1 "$f")"
  copy1_txt="$(nth_copy_text 1 "$f")"
  copy2_ln="$(nth_copy_line 2 "$f")"
  dl_ln="$(line_of 'go[[:space:]]+mod[[:space:]]+download' "$f")"
  build_ln="$(line_of 'go[[:space:]]+build' "$f")"

  if [ -z "$apk_ln" ] || [ -z "$copy1_ln" ] || [ -z "$dl_ln" ] || [ -z "$build_ln" ]; then
    bad "缺指令：apk add / COPY / go mod download / go build 都得在"
    hint "你可能删多了，对照题目里原来的指令补回去"
    return 1
  fi
  if [ "$apk_ln" -gt "$copy1_ln" ]; then
    bad "错误 3 没改：apk add git 还在 COPY 后面（第 $apk_ln 行 vs 第 $copy1_ln 行）"
    hint "装系统包几个月不变，挪到 WORKDIR 下面、所有 COPY 之前"
    return 1
  fi
  if ! grep -q 'go\.mod' <<<"$copy1_txt" \
     || grep -q -E 'COPY[[:space:]]+\.[[:space:]]' <<<"$copy1_txt"; then
    bad "错误 1 没改：第一条 COPY 应该【只】复制 go.mod，现在是：$copy1_txt"
    hint "第一条写 COPY go.mod ./ ，源码等 go mod download 之后再复制"
    return 1
  fi
  if [ -z "$copy2_ln" ] || [ "$copy2_ln" -lt "$dl_ln" ]; then
    bad "错误 1 没改完：go mod download 之后要再有一条 COPY 把源码复制进去"
    hint "顺序：COPY go.mod ./ → RUN go mod download → COPY . .（或 COPY *.go ./）→ RUN go build"
    return 1
  fi
  if [ "$build_ln" -lt "$copy2_ln" ]; then
    bad "go build 跑在复制源码之前 —— 编译时还没有源码"
    hint "RUN go build 放在复制源码那条 COPY 后面"
    return 1
  fi
  ok "指令顺序正确：apk add → COPY go.mod → go mod download → COPY 源码 → go build"

  # ---- 真实构建 + 运行 ----
  cp -R "$dir" "$work"
  if ! build_plain "$work" "$tag" "$log1"; then
    bad "docker build 失败（看上面的日志）"
    hint "如果报 go.sum not found：今天没有 go.sum，第一条 COPY 只写 go.mod"
    return 1
  fi
  ok "docker build 成功"

  out="$(docker run --rm "$tag" 2>&1 || true)"
  if [ "$out" != "Hello, DevOps!" ]; then
    bad "docker run 输出不对：期望 'Hello, DevOps!'，实际 '$out'"
    hint "CMD 应该保持 [\"greet\"]，go build 的 -o 应该是 /usr/local/bin/greet"
    return 1
  fi
  if ! docker run --rm "$tag" git --version >/dev/null 2>&1; then
    bad "镜像里没有 git"
    hint "RUN apk add --no-cache git 不能删"
    return 1
  fi
  ok "运行输出 Hello, DevOps!，git 可用"

  # ---- 缓存实验：只改 main.go ----
  printf '\n// cache-bust %s\n' "$(date +%s)" >>"$work/main.go"
  if ! build_plain "$work" "$tag" "$log2"; then
    bad "改完 main.go 后第二次 build 失败"
    return 1
  fi
  st="$(step_status 'apk add' "$log2")"
  if [ "$st" != "CACHED" ]; then
    bad "改了 main.go 后，apk add 这一步是 $st（应该是 CACHED）"
    hint "apk add 前面不能有任何会被源码改动影响的 COPY"
    return 1
  fi
  st="$(step_status 'go mod download' "$log2")"
  if [ "$st" != "CACHED" ]; then
    bad "改了 main.go 后，go mod download 是 $st（应该是 CACHED）"
    hint "go mod download 前面只能 COPY go.mod，不能把 main.go 也带进去"
    return 1
  fi
  st="$(step_status 'go build' "$log2")"
  if [ "$st" != "RAN" ]; then
    bad "改了 main.go 后，go build 是 $st（应该重新编译）"
    hint "源码变了必须重编译 —— 检查复制源码的 COPY 有没有把 main.go 带进去"
    return 1
  fi
  ok "缓存实验：改 main.go 后 apk add、go mod download 走缓存，只有 go build 重跑"
  return 0
}

# ======================================================================
# 练习 3
# ======================================================================
check_ex3() {
  local dir="$SCRIPT_DIR/ex3-web-layers" f work tag log1 log2 log3 st body i
  f="$dir/Dockerfile"
  work="$TMP_ROOT/ex3"
  tag="devops-drills/day15-ex3:check"
  log1="$TMP_ROOT/ex3-1.log"
  log2="$TMP_ROOT/ex3-2.log"
  log3="$TMP_ROOT/ex3-3.log"
  echo "练习 3：ex3-web-layers/Dockerfile"

  # ---- 静态检查 ----
  if [ -z "$(line_of '^[[:space:]]*FROM[[:space:]]+golang:1\.25-alpine' "$f")" ]; then
    bad "TODO 1：基础镜像应该是 golang:1.25-alpine"
    hint "写 FROM golang:1.25-alpine"
    return 1
  fi
  if [ -n "$(line_of '^[[:space:]]*COPY[[:space:]]+\.[[:space:]]+\.' "$f")" ]; then
    bad "用了 COPY . . —— 题目禁止"
    hint "拆开：COPY go.mod ./ 、COPY *.go ./ 、COPY public/ /srv/public/ 各自一条"
    return 1
  fi
  if [ -z "$(line_of '^[[:space:]]*CMD[[:space:]]*\[' "$f")" ]; then
    bad "TODO 8：没有 exec 形式的 CMD"
    hint "写成 CMD [\"web\"]（方括号 + 双引号）"
    return 1
  fi
  ok "静态检查通过：golang:1.25-alpine、没有 COPY . .、CMD 是 exec 形式"

  # ---- 第 1 次构建 ----
  cp -R "$dir" "$work"
  if ! build_plain "$work" "$tag" "$log1"; then
    bad "docker build 失败（看上面的日志）"
    hint "常见原因：COPY 多个文件时目标没以 / 结尾（要写 ./）；go build 跑在复制源码之前"
    return 1
  fi
  ok "docker build 成功"

  # ---- 运行 ----
  docker rm -f "$EX3_CONTAINER" >/dev/null 2>&1 || true
  if ! docker run -d --name "$EX3_CONTAINER" -p "127.0.0.1:${EX3_PORT}:8080" "$tag" >/dev/null 2>"$TMP_ROOT/ex3-run.err"; then
    bad "容器启动失败：$(cat "$TMP_ROOT/ex3-run.err")"
    if grep -q 'executable file not found' "$TMP_ROOT/ex3-run.err"; then
      hint "找不到可执行文件：go build 的 -o 要是 /usr/local/bin/web，CMD 要写 [\"web\"]"
    else
      hint "如果是端口 ${EX3_PORT} 被占用（port is already allocated）：关掉占用它的程序再跑"
    fi
    return 1
  fi
  CONTAINER_STARTED=1
  body=""
  i=0
  while [ "$i" -lt 15 ]; do
    if body="$(curl -fsS "http://127.0.0.1:${EX3_PORT}/healthz" 2>/dev/null)"; then
      break
    fi
    body=""
    i=$((i + 1))
    sleep 1
  done
  if [ "$body" != "ok" ]; then
    bad "/healthz 没返回 ok（等了 15 秒）"
    hint "容器日志如下 —— 程序是不是没启动？CMD 写的是不是 web？编译产物在不在 /usr/local/bin/web？"
    docker logs "$EX3_CONTAINER" 2>&1 | tail -n 10 | sed 's/^/      /'
    return 1
  fi
  body="$(curl -fsS "http://127.0.0.1:${EX3_PORT}/" 2>/dev/null || true)"
  if ! grep -q 'Day 15' <<<"$body"; then
    bad "/ 返回的网页里没有 'Day 15' —— 静态网页没放到 /srv/public/"
    hint "写 COPY public/ /srv/public/ （复制的是 public 目录里面的内容）"
    return 1
  fi
  docker rm -f "$EX3_CONTAINER" >/dev/null 2>&1 || true
  CONTAINER_STARTED=0
  ok "容器运行正常：/healthz 返回 ok，/ 返回首页"

  # ---- 缓存实验 A：只改网页 ----
  printf '<!-- cache-bust %s -->\n' "$(date +%s)" >>"$work/public/index.html"
  if ! build_plain "$work" "$tag" "$log2"; then
    bad "改完 index.html 后 build 失败"
    return 1
  fi
  st="$(step_status 'go mod download' "$log2")"
  if [ "$st" != "CACHED" ]; then
    bad "只改了网页，go mod download 却是 $st（应该 CACHED）"
    hint "go mod download 前面只能复制 go.mod"
    return 1
  fi
  st="$(step_status 'go build' "$log2")"
  if [ "$st" != "CACHED" ]; then
    bad "只改了网页，go build 却是 $st —— 改 HTML 触发了重新编译"
    hint "COPY public/ 要排在 RUN go build 【之后】；复制源码时只复制 *.go，别把 public 带进去"
    return 1
  fi
  ok "缓存实验 A：只改网页 → go mod download、go build 都走缓存"

  # ---- 缓存实验 B：只改 Go 源码 ----
  printf '\n// cache-bust %s\n' "$(date +%s)" >>"$work/main.go"
  if ! build_plain "$work" "$tag" "$log3"; then
    bad "改完 main.go 后 build 失败"
    return 1
  fi
  st="$(step_status 'go mod download' "$log3")"
  if [ "$st" != "CACHED" ]; then
    bad "只改了 main.go，go mod download 却是 $st（应该 CACHED）"
    hint "复制 .go 源码的 COPY 要放在 go mod download 之后"
    return 1
  fi
  st="$(step_status 'go build' "$log3")"
  if [ "$st" != "RAN" ]; then
    bad "改了 main.go，go build 却是 $st（应该重新编译）"
    hint "检查复制源码的 COPY：*.go 有没有真的复制进去"
    return 1
  fi
  ok "缓存实验 B：只改 main.go → go mod download 走缓存，go build 重跑"
  return 0
}

# ======================================================================
run_check() {
  # 直接写出函数名（不用 "check_ex$1" 拼接），shellcheck 才看得出这些函数被调用了
  case "$1" in
    1) check_ex1 ;;
    2) check_ex2 ;;
    3) check_ex3 ;;
  esac
}

run_one() {
  # $1=题号
  if run_check "$1"; then
    PASS=$((PASS + 1))
  else
    FAIL=$((FAIL + 1))
  fi
  echo
}

case "$ONLY" in
  all) run_one 1; run_one 2; run_one 3 ;;
  1|2|3) run_one "$ONLY" ;;
  *) printf '用法：%s [1|2|3]\n' "$0" >&2; exit 2 ;;
esac

TOTAL=$((PASS + FAIL))
if [ "$FAIL" -eq 0 ]; then
  printf '🎯 %d/%d 全部通过。git add / commit / push，收工。\n' "$PASS" "$TOTAL"
  exit 0
fi
printf '结果：%d/%d 通过，%d 题没过。按 ✗ 下面的 → 提示改，改完再跑 ./check.sh\n' "$PASS" "$TOTAL" "$FAIL"
exit 1
