#!/usr/bin/env bash
# Day 19 自动检查 · Linux 第 4 课：管道与重定向
#
# 用法（在 devops-drills 仓库根目录）：
#   bash day19-linux-pipes-redirection/check.sh
#
# 练习脚本会在 Docker 的 ubuntu:24.04 容器里运行（和平时练 Linux 的环境一致），
# 所以 Mac 上要先打开 Docker Desktop。兼容 macOS 自带的 bash 3.2。

set -euo pipefail

LESSON_DIR="$(cd "$(dirname "$0")" && pwd)"
LESSON="$(basename "$LESSON_DIR")"
IMAGE="ubuntu:24.04"
WORK="$LESSON_DIR/.check-work"

trap 'rm -rf "$WORK"' EXIT

CUR_FAIL=0
PASSED=0
ok()  { printf '  ✓ %s\n' "$1"; }
bad() { printf '  ✗ %s\n' "$1"; CUR_FAIL=1; }
indent() { sed 's/^/      /' "$1"; }

need() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "缺少工具：$1。请先安装：$2" >&2
    exit 2
  fi
}

need shellcheck "brew install shellcheck"

# DAY19_LOCAL=1 时直接用本机 bash 运行（只给没有 Docker 的 Linux 环境用；
# macOS 自带的 wc/uniq 输出格式和 Ubuntu 不同，会被误判，Mac 上请用 Docker）。
if [[ "${DAY19_LOCAL:-0}" != "1" ]]; then
  need docker "安装 Docker Desktop：brew install --cask docker"
  if ! docker info >/dev/null 2>&1; then
    echo "Docker 没有在运行。先打开 Docker Desktop，等它启动完成再跑检查。" >&2
    exit 2
  fi
  if ! docker image inspect "$IMAGE" >/dev/null 2>&1; then
    echo "第一次运行，先拉取 $IMAGE 镜像……"
    docker pull "$IMAGE" >/dev/null
  fi
fi

# 准备一个干净的工作目录：复制练习和数据进去，不弄脏你的目录
rm -rf "$WORK"
mkdir -p "$WORK"
cp -R "$LESSON_DIR/data" "$WORK/data"
cp "$LESSON_DIR"/ex*.sh "$WORK/"

# 在容器里运行：run_ex <脚本名> [参数...]；stdout→$WORK/.stdout，stderr→$WORK/.stderr，退出码→RC
run_ex() {
  local script="$1"
  shift
  rm -rf "$WORK/out" "$WORK/sort"
  set +e
  if [[ "${DAY19_LOCAL:-0}" == "1" ]]; then
    (cd "$WORK" && bash "$script" "$@") > "$WORK/.stdout" 2> "$WORK/.stderr"
  else
    docker run --rm --user "$(id -u):$(id -g)" -v "$WORK":/work -w /work "$IMAGE" \
      bash "$script" "$@" > "$WORK/.stdout" 2> "$WORK/.stderr"
  fi
  RC=$?
  set -e
}

# 比较文件内容和期望字符串：same_as <文件> <期望内容>
same_as() {
  [[ -f "$1" ]] && [[ "$(cat "$1")" == "$2" ]]
}

# 静态检查：失败只记 ✗，不中断——后面照样运行脚本，给你逐条反馈
lint() {
  local f="$1"
  if ! bash -n "$f" 2> "$WORK/.lint"; then
    bad "语法错误（bash -n）："
    indent "$WORK/.lint"
  elif ! shellcheck "$f" > "$WORK/.lint" 2>&1; then
    bad "shellcheck 有警告（要求零警告；README 第 10 节列了常见的几条）："
    indent "$WORK/.lint"
  else
    ok "通过 bash -n 和 shellcheck"
  fi
}

APP="$WORK/data/app.log"
ERR_LINES="$(grep ERROR "$APP")"
WARN_LINES="$(grep WARN "$APP")"
NOISY_OUT="$(printf 'stdout: 第 1 行正常输出\nstdout: 第 2 行正常输出')"
NOISY_ERR="stderr: 警告，磁盘快满了"
NOISY_ALL="$(printf 'stdout: 第 1 行正常输出\nstderr: 警告，磁盘快满了\nstdout: 第 2 行正常输出')"

# ───────────────────────── 练习 1 ─────────────────────────
echo "练习 1：$LESSON/ex1-redirect.sh"
CUR_FAIL=0
lint "$WORK/ex1-redirect.sh"
run_ex ex1-redirect.sh
if [[ "$RC" -ne 0 ]]; then
  bad "脚本运行失败，退出码 $RC。stderr："
  indent "$WORK/.stderr"
else
  out="$WORK/out/errors.txt"
  if same_as "$out" "$(printf '%s\n%s' "$ERR_LINES" "$WARN_LINES")"; then
    ok "TODO 1、2：out/errors.txt 先是 3 行 ERROR，后面追加了 2 行 WARN"
  elif same_as "$out" "$WARN_LINES"; then
    bad "TODO 2：out/errors.txt 里只剩 WARN 行——第二条用了 > 把 ERROR 行覆盖掉了，追加要用 >>"
  elif same_as "$out" "$ERR_LINES"; then
    bad "TODO 2：out/errors.txt 里只有 ERROR 行，WARN 行没有追加进去"
  elif [[ ! -f "$out" ]]; then
    bad "TODO 1：没有生成 out/errors.txt"
  else
    bad "TODO 1、2：out/errors.txt 内容不对。期望先 3 行 ERROR、再 2 行 WARN（分两条命令写），实际："
    indent "$out"
  fi

  first="$(head -n 1 "$WORK/.stdout")"
  if [[ "$first" == "5" ]]; then
    ok "TODO 3：只打印了数字 5"
  elif [[ "$first" == *"errors.txt"* ]]; then
    bad "TODO 3：打印出来带了文件名（\"$first\"）。用 wc -l < 文件，让 wc 从 stdin 读，就不会带文件名（README 第 4 节）"
  else
    bad "TODO 3：屏幕第 1 行应该是 5，实际是 \"$first\""
  fi

  if same_as "$WORK/out/noisy-out.txt" "$NOISY_OUT" && same_as "$WORK/out/noisy-err.txt" "$NOISY_ERR"; then
    ok "TODO 4：stdout 和 stderr 分别进了两个文件"
  else
    bad "TODO 4：out/noisy-out.txt 应只有 2 行 stdout，out/noisy-err.txt 应只有 1 行 stderr。写法：命令 > 文件1 2> 文件2（README 第 3 节）"
  fi

  rest="$(tail -n +2 "$WORK/.stdout")"
  if [[ -s "$WORK/.stderr" ]]; then
    bad "TODO 4/5：有内容漏到了 stderr（屏幕上会看到）。TODO 5 要用 2>/dev/null 丢掉 stderr。漏出来的是："
    indent "$WORK/.stderr"
  elif [[ "$rest" == "$NOISY_OUT" ]]; then
    ok "TODO 5：屏幕上只有 noisy.sh 的 2 行 stdout，stderr 被丢掉了"
  else
    bad "TODO 5：数字后面应该正好是 noisy.sh 的 2 行 stdout。实际屏幕输出："
    indent "$WORK/.stdout"
  fi
fi
if [[ "$CUR_FAIL" -eq 0 ]]; then echo "  → 练习 1 ✓ 通过"; PASSED=$((PASSED + 1)); else echo "  → 练习 1 ✗ 未通过"; fi
echo

# ───────────────────────── 练习 2 ─────────────────────────
echo "练习 2：$LESSON/ex2-fix.sh"
CUR_FAIL=0
lint "$WORK/ex2-fix.sh"
run_ex ex2-fix.sh
if [[ "$RC" -ne 0 ]]; then
  bad "脚本运行失败，退出码 $RC。stderr："
  indent "$WORK/.stderr"
else
  if same_as "$WORK/out/report.txt" "$(printf '%s\n%s' "$ERR_LINES" "$WARN_LINES")"; then
    ok "BUG 1：out/report.txt 先 ERROR 后 WARN"
  else
    bad "BUG 1：out/report.txt 应先有 3 行 ERROR、再有 2 行 WARN。第二条要用 >> 追加"
  fi

  if [[ -e "$WORK/sort" ]]; then
    bad "BUG 2：运行后目录里又生成了叫 sort 的文件——> 是写文件，要把输出交给 sort 命令得用 |"
  elif ! grep -Eq '^[[:space:]]*grep[[:space:]]+ERROR[[:space:]]+data/app\.log[[:space:]]*\|[[:space:]]*sort[[:space:]]*$' "$WORK/ex2-fix.sh"; then
    bad "BUG 2：这一步应是 grep ERROR data/app.log | sort（不要改成别的写法）"
  else
    ok "BUG 2：用管道把 ERROR 行交给 sort"
  fi

  if same_as "$WORK/out/all.txt" "$NOISY_OUT" || [[ -s "$WORK/.stderr" ]]; then
    bad "BUG 3：stderr 没进文件，还是漏到了屏幕上。重定向从左往右生效，2>&1 要写在 > 文件 的后面（README 第 3 节）"
  elif same_as "$WORK/out/all.txt" "$NOISY_ALL"; then
    ok "BUG 3：stdout 和 stderr 都进了 out/all.txt"
  else
    bad "BUG 3：out/all.txt 应包含 noisy.sh 的全部 3 行输出"
  fi

  if same_as "$WORK/out/run.log" "$(printf 'start\ndone')"; then
    ok "BUG 4：out/run.log 有 start 和 done 两行"
  else
    bad "BUG 4：out/run.log 应该是 start、done 两行。第二个 tee 要加 -a 追加"
  fi

  expected_stdout="$(printf '%s\nstart\ndone' "$(grep ERROR "$APP" | sort)")"
  if [[ "$(cat "$WORK/.stdout")" == "$expected_stdout" ]]; then
    ok "屏幕输出正确：排好序的 3 行 ERROR + start + done"
  else
    bad "屏幕输出不对。期望："
    printf '%s\n' "$expected_stdout" | sed 's/^/      /'
    echo "    实际："
    indent "$WORK/.stdout"
  fi
fi
if [[ "$CUR_FAIL" -eq 0 ]]; then echo "  → 练习 2 ✓ 通过"; PASSED=$((PASSED + 1)); else echo "  → 练习 2 ✗ 未通过"; fi
echo

# ───────────────────────── 练习 3 ─────────────────────────
echo "练习 3：$LESSON/ex3-report.sh"
CUR_FAIL=0

EXPECTED_MAIN="== 访问日志报告 ==
总请求数: 20
5xx 错误数: 3
Top 3 IP:
      7 10.0.0.5
      5 10.0.0.2
      4 10.0.0.9
404 路径:
/admin
/wp-login.php"

mkdir -p "$WORK/data-alt"
cat > "$WORK/data-alt/access.log" <<'EOF'
192.168.1.20 - - [25/Dec/2026:09:00:00 +0800] "GET /shop HTTP/1.1" 200 800
192.168.1.10 - - [25/Dec/2026:09:00:05 +0800] "GET /shop HTTP/1.1" 200 800
192.168.1.10 - - [25/Dec/2026:09:00:09 +0800] "GET /.env HTTP/1.1" 404 90
192.168.1.30 - - [25/Dec/2026:09:00:15 +0800] "GET /cart HTTP/1.1" 500 30
192.168.1.10 - - [25/Dec/2026:09:00:20 +0800] "GET /shop HTTP/1.1" 200 800
192.168.1.20 - - [25/Dec/2026:09:00:25 +0800] "GET /.git/config HTTP/1.1" 404 90
192.168.1.10 - - [25/Dec/2026:09:00:30 +0800] "GET /.env HTTP/1.1" 404 90
192.168.1.20 - - [25/Dec/2026:09:00:35 +0800] "GET /cart HTTP/1.1" 200 400
EOF
EXPECTED_ALT="== 访问日志报告 ==
总请求数: 8
5xx 错误数: 1
Top 3 IP:
      4 192.168.1.10
      3 192.168.1.20
      1 192.168.1.30
404 路径:
/.env
/.git/config"

# check_report <标签> <期望输出> [日志参数]
check_report() {
  local label="$1" expected="$2"
  shift 2
  run_ex ex3-report.sh "$@"
  if [[ "$RC" -ne 0 ]]; then
    bad "$label：脚本运行失败，退出码 $RC。stderr："
    indent "$WORK/.stderr"
    return
  fi
  local got
  got="$(cat "$WORK/.stdout")"
  if [[ "$got" != "$expected" ]]; then
    bad "$label：屏幕输出不对。期望："
    printf '%s\n' "$expected" | sed 's/^/      /'
    echo "    实际："
    indent "$WORK/.stdout"
    if [[ "$got" == *"access.log"* ]]; then
      echo "    提示：输出里出现了文件名——TODO 1 用 wc -l < \"\$log\"（README 第 4 节）"
    fi
    return
  fi
  ok "$label：屏幕输出完全正确"
  if [[ ! -f "$WORK/out/report.txt" ]]; then
    bad "$label：TODO 5 没有生成 out/report.txt——在 } 后面用 | tee \"\$report\"（README 第 7、9 节）"
  elif [[ "$(cat "$WORK/out/report.txt")" != "$expected" ]]; then
    bad "$label：TODO 5 out/report.txt 和屏幕输出不一致——整个 { } 块的输出都要经过 tee"
  else
    ok "$label：out/report.txt 和屏幕输出一致"
  fi
}

lint "$WORK/ex3-report.sh"
if ! grep -Eq '^[[:space:]]*}[[:space:]]*\|[[:space:]]*tee[[:space:]]' "$WORK/ex3-report.sh"; then
  bad "TODO 5：右花括号后面应该接 | tee \"\$report\"，让整块输出同时上屏和写文件"
fi
check_report "默认日志 data/access.log" "$EXPECTED_MAIN"
check_report "换一份日志（防写死）" "$EXPECTED_ALT" data-alt/access.log
if [[ "$CUR_FAIL" -eq 0 ]]; then echo "  → 练习 3 ✓ 通过"; PASSED=$((PASSED + 1)); else echo "  → 练习 3 ✗ 未通过"; fi
echo

echo "结果：$PASSED/3 通过"
if [[ "$PASSED" -eq 3 ]]; then
  echo "全部通过。git add / commit / push 吧。"
  exit 0
fi
exit 1
