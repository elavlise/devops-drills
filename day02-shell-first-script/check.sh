#!/usr/bin/env bash
#
# Day 02 · Shell 脚本第 1 课 —— 自动检查
#
# 用法：
#   ./check.sh        检查全部 5 题
#   ./check.sh 3      只检查第 3 题
#
# 每道题都会：
#   1. 确认已删除 "# I AM NOT DONE"
#   2. bash -n 语法检查
#   3. 检查 shebang 与 set -euo pipefail
#   4. shellcheck 必须零警告
#   5. 真实运行脚本（多种输入），比对 stdout / stderr / 退出码 / 生成的文件
#
# 退出码：全部通过为 0，有失败为 1，用法错误或缺基础命令为 2。
# 兼容 macOS 自带的 bash 3.2 和 Homebrew 的 bash 5.x。

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
readonly TOTAL=5

if [[ -t 1 ]]; then
  readonly C_OK=$'\033[32m' C_BAD=$'\033[31m' C_DIM=$'\033[2m' C_RST=$'\033[0m'
else
  readonly C_OK='' C_BAD='' C_DIM='' C_RST=''
fi

die() {
  printf '%s错误：%s%s\n' "$C_BAD" "$*" "$C_RST" >&2
  exit 2
}

# ---------- 参数 ----------
only=""
if (( $# > 1 )); then
  die "最多一个参数。用法：./check.sh [1-${TOTAL}]"
elif (( $# == 1 )); then
  case "$1" in
    [1-5]) only="$1" ;;
    *) die "题号必须是 1 到 ${TOTAL}，你给的是：$1" ;;
  esac
fi
readonly only

# ---------- 工具检查 ----------
for tool in bash grep sed awk cmp mktemp date id env; do
  command -v "$tool" >/dev/null 2>&1 || die "缺少基础命令 ${tool}，系统环境异常"
done

have_shellcheck=0
if command -v shellcheck >/dev/null 2>&1; then
  have_shellcheck=1
else
  printf '%s提示：没装 shellcheck，每道题的静态检查都会判失败。安装：brew install shellcheck%s\n\n' \
    "$C_BAD" "$C_RST"
fi
readonly have_shellcheck

# ---------- 临时工作区 ----------
WORK_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/day02-check.XXXXXX")"
readonly WORK_ROOT
trap 'rm -rf -- "$WORK_ROOT"' EXIT

readonly REASON_FILE="$WORK_ROOT/reasons.txt"
LAST_RC=0

# ---------- 工具函数 ----------

# 记录一条失败原因
add_reason() {
  printf '      - %s\n' "$*" >> "$REASON_FILE"
}

# 把一个文件的内容（最多 30 行）缩进后附到失败原因里；空文件显示 (空)
add_block() {
  if [[ ! -s "$1" ]]; then
    printf '          (空)\n' >> "$REASON_FILE"
  else
    head -n 30 "$1" | sed 's/^/          | /' >> "$REASON_FILE"
  fi
}

# 运行命令，stdout/stderr 存到 $WORK_ROOT/<名字>.out / .err，退出码存到 LAST_RC
# 用法：run_capture <名字> <命令> [参数...]
run_capture() {
  local name="$1"
  shift
  LAST_RC=0
  "$@" >"$WORK_ROOT/$name.out" 2>"$WORK_ROOT/$name.err" </dev/null || LAST_RC=$?
}

# 在指定目录里用 bash 运行脚本；其余参数是 env 的参数（-u VAR、VAR=value）
# 用法：run_in_dir <名字> <目录> <脚本> [env 参数...]
run_in_dir() {
  local name="$1" dir="$2" script="$3"
  shift 3
  run_capture "$name" env ${1+"$@"} bash -c 'cd -- "$1" && exec bash -- "$2"' _ "$dir" "$script"
}

# 断言上一次运行成功
expect_success() {
  local name="$1" label="$2"
  if (( LAST_RC != 0 )); then
    add_reason "${label}：脚本以退出码 ${LAST_RC} 失败了。stderr："
    add_block "$WORK_ROOT/$name.err"
    return 1
  fi
}

# 断言上一次运行失败（退出码非 0）
expect_failure() {
  local label="$1"
  if (( LAST_RC == 0 )); then
    add_reason "${label}：脚本应该以非 0 退出码失败，实际退出码是 0"
    return 1
  fi
}

# 比对 stdout 与 $WORK_ROOT/<名字>.expected
expect_stdout() {
  local name="$1" label="$2"
  if ! cmp -s "$WORK_ROOT/$name.expected" "$WORK_ROOT/$name.out"; then
    add_reason "${label}：stdout 不对。期望："
    add_block "$WORK_ROOT/$name.expected"
    add_reason "实际（看起来一样？检查结尾是否少了 \\n、是否多了空格）："
    add_block "$WORK_ROOT/$name.out"
    return 1
  fi
}

# 所有题共用的静态检查。
# 返回 0 = 全过；1 = 有问题但可以继续跑运行检查；2 = 不能继续
common_checks() {
  local f="$1" bad=0 first_line
  if [[ ! -f "$f" ]]; then
    add_reason "找不到文件 $(basename -- "$f")（解压位置对吗？）"
    return 2
  fi
  if grep -q '^# I AM NOT DONE' "$f"; then
    add_reason "还没做完：文件里还有 '# I AM NOT DONE'。做完后删掉这一行，检查才会开始。"
    return 2
  fi
  if ! bash -n -- "$f" 2>"$WORK_ROOT/syntax.err"; then
    add_reason "bash -n 语法检查失败："
    add_block "$WORK_ROOT/syntax.err"
    return 2
  fi
  first_line="$(head -n 1 "$f")"
  if [[ "$first_line" != '#!/usr/bin/env bash' ]]; then
    add_reason "第 1 行必须是 #!/usr/bin/env bash，实际是：${first_line}"
    if [[ "$first_line" == *$'\r' ]]; then
      add_reason "文件是 Windows 换行（CRLF），请在编辑器里改成 LF"
    fi
    bad=1
  fi
  if ! grep -Eq '^[[:space:]]*set -euo pipefail[[:space:]]*$' "$f"; then
    add_reason "缺少严格模式：要有单独一行 set -euo pipefail"
    bad=1
  fi
  if (( have_shellcheck )); then
    if ! shellcheck --shell=bash -- "$f" >"$WORK_ROOT/sc.out" 2>&1; then
      add_reason "shellcheck 有警告（要求零警告）："
      add_block "$WORK_ROOT/sc.out"
      bad=1
    fi
  else
    add_reason "没装 shellcheck，无法静态检查。安装：brew install shellcheck"
    bad=1
  fi
  return "$bad"
}

# ---------- 第 1 题 ----------
check_ex01() {
  local f="$SCRIPT_DIR/ex01_hello.sh" ok=0 rc=0
  common_checks "$f" || rc=$?
  if (( rc == 2 )); then return 1; fi
  if (( rc == 1 )); then ok=1; fi

  if grep -Eq '^[[:space:]]*echo([[:space:]]|$)' "$f"; then
    add_reason "题目要求用 printf，不要用 echo"
    ok=1
  fi

  if [[ -x "$f" ]]; then
    run_capture ex01 "$f"
  else
    add_reason "没有可执行权限，./ex01_hello.sh 无法直接运行。修复：chmod +x ex01_hello.sh"
    ok=1
    run_capture ex01 bash -- "$f"
  fi
  expect_success ex01 "运行 ./ex01_hello.sh" || ok=1
  printf 'Hello, DevOps!\n' > "$WORK_ROOT/ex01.expected"
  expect_stdout ex01 "运行 ./ex01_hello.sh" || ok=1
  return "$ok"
}

# ---------- 第 2 题 ----------
check_ex02() {
  local f="$SCRIPT_DIR/ex02_variables.sh" ok=0 rc=0
  local probe="$WORK_ROOT/ex02_probe.sh"
  common_checks "$f" || rc=$?
  if (( rc == 2 )); then return 1; fi
  if (( rc == 1 )); then ok=1; fi

  run_capture ex02 bash -- "$f"
  expect_success ex02 "原样运行" || ok=1
  printf 'Deploying web-api v1.4.2 to staging\nArtifact: web-api_v1.4.2.tar.gz\n' > "$WORK_ROOT/ex02.expected"
  expect_stdout ex02 "原样运行" || ok=1

  # 换掉 app_name 和 version 的值再跑：artifact 写死的话这里会露馅
  sed -E \
    -e 's/^([[:space:]]*(readonly[[:space:]]+|declare[[:space:]]+-r[[:space:]]+)?)app_name=.*/\1app_name="probe-app"/' \
    -e 's/^([[:space:]]*(readonly[[:space:]]+|declare[[:space:]]+-r[[:space:]]+)?)version=.*/\1version="9.9.9"/' \
    "$f" > "$probe"
  if ! grep -q 'probe-app' "$probe" || ! grep -q '9\.9\.9' "$probe"; then
    add_reason "找不到以 app_name= 和 version= 开头的赋值行（每个变量单独一行赋值）"
    return 1
  fi
  run_capture ex02p bash -- "$probe"
  expect_success ex02p "把 app_name/version 换成 probe-app/9.9.9 后运行" || ok=1
  printf 'Deploying probe-app v9.9.9 to staging\nArtifact: probe-app_v9.9.9.tar.gz\n' > "$WORK_ROOT/ex02p.expected"
  expect_stdout ex02p "把 app_name/version 换成 probe-app/9.9.9 后运行（artifact 是不是写死了？）" || ok=1
  return "$ok"
}

# ---------- 第 3 题 ----------
check_ex03() {
  local f="$SCRIPT_DIR/ex03_quoting.sh" ok=0 rc=0 today
  local d="$WORK_ROOT/ex03-run" dp="$WORK_ROOT/ex03-probe-run"
  local probe="$WORK_ROOT/ex03_probe.sh"
  common_checks "$f" || rc=$?
  if (( rc == 2 )); then return 1; fi
  if (( rc == 1 )); then ok=1; fi

  today="$(date +%F)"
  mkdir -p -- "$d" "$dp"

  run_in_dir ex03 "$d" "$f"
  expect_success ex03 "第一次运行" || ok=1
  printf 'Literal: %s\nSaved to: monthly reports/summary.txt\nDate: %s\n' "\$HOME" "$today" > "$WORK_ROOT/ex03.expected"
  expect_stdout ex03 "第一次运行" || ok=1

  if [[ ! -d "$d/monthly reports" ]]; then
    add_reason "没有建出目录 \"monthly reports\""
    ok=1
  fi
  if [[ -e "$d/monthly" || -e "$d/reports" ]]; then
    add_reason "出现了 monthly / reports 这样被拆开的目录：变量展开没加双引号，被单词拆分了"
    ok=1
  fi
  printf 'status=ok\n' > "$WORK_ROOT/ex03.summary.expected"
  if [[ ! -f "$d/monthly reports/summary.txt" ]]; then
    add_reason "没有生成 \"monthly reports/summary.txt\""
    ok=1
  elif ! cmp -s "$WORK_ROOT/ex03.summary.expected" "$d/monthly reports/summary.txt"; then
    add_reason "summary.txt 内容不对。期望："
    add_block "$WORK_ROOT/ex03.summary.expected"
    add_reason "实际："
    add_block "$d/monthly reports/summary.txt"
    ok=1
  fi

  run_in_dir ex03b "$d" "$f"
  expect_success ex03b "在同一目录第二次运行（要求可重复运行）" || ok=1

  # 换掉 report_dir 的值再跑：第 2 行写死的话会露馅
  sed -E 's/^([[:space:]]*(readonly[[:space:]]+)?)report_dir=.*/\1report_dir="probe dir"/' "$f" > "$probe"
  if ! grep -q 'probe dir' "$probe"; then
    add_reason "找不到以 report_dir= 开头的赋值行（不要改动它的写法）"
    return 1
  fi
  run_in_dir ex03p "$dp" "$probe"
  expect_success ex03p "把 report_dir 换成 \"probe dir\" 后运行" || ok=1
  printf 'Literal: %s\nSaved to: probe dir/summary.txt\nDate: %s\n' "\$HOME" "$today" > "$WORK_ROOT/ex03p.expected"
  expect_stdout ex03p "把 report_dir 换成 \"probe dir\" 后运行（路径是不是写死了？）" || ok=1
  if [[ ! -f "$dp/probe dir/summary.txt" ]]; then
    add_reason "把 report_dir 换成 \"probe dir\" 后，没有生成 \"probe dir/summary.txt\""
    ok=1
  fi
  return "$ok"
}

# ---------- 第 4 题 ----------
check_ex04() {
  local f="$SCRIPT_DIR/ex04_env_defaults.sh" ok=0 rc=0
  common_checks "$f" || rc=$?
  if (( rc == 2 )); then return 1; fi
  if (( rc == 1 )); then ok=1; fi

  run_capture ex04a env -u LOG_LEVEL DEPLOY_TARGET=prod-cluster bash -- "$f"
  expect_success ex04a "只设 DEPLOY_TARGET=prod-cluster" || ok=1
  printf 'log level: info\ntarget: prod-cluster\n' > "$WORK_ROOT/ex04a.expected"
  expect_stdout ex04a "只设 DEPLOY_TARGET=prod-cluster" || ok=1

  run_capture ex04b env LOG_LEVEL=debug DEPLOY_TARGET=prod-cluster bash -- "$f"
  expect_success ex04b "LOG_LEVEL=debug DEPLOY_TARGET=prod-cluster" || ok=1
  printf 'log level: debug\ntarget: prod-cluster\n' > "$WORK_ROOT/ex04b.expected"
  expect_stdout ex04b "LOG_LEVEL=debug DEPLOY_TARGET=prod-cluster" || ok=1

  run_capture ex04c env LOG_LEVEL= DEPLOY_TARGET=prod-cluster bash -- "$f"
  expect_success ex04c "LOG_LEVEL 为空字符串" || ok=1
  printf 'log level: info\ntarget: prod-cluster\n' > "$WORK_ROOT/ex04c.expected"
  expect_stdout ex04c "LOG_LEVEL 为空字符串（应按 info 处理，用 :- 而不是 -）" || ok=1

  local label
  for case_name in unset empty; do
    if [[ "$case_name" == unset ]]; then
      label="不设 DEPLOY_TARGET"
      run_capture ex04d env -u LOG_LEVEL -u DEPLOY_TARGET bash -- "$f"
    else
      label="DEPLOY_TARGET 为空字符串"
      run_capture ex04d env -u LOG_LEVEL DEPLOY_TARGET= bash -- "$f"
    fi
    expect_failure "$label" || ok=1
    if [[ -s "$WORK_ROOT/ex04d.out" ]]; then
      add_reason "${label}：stdout 应该为空（先校验必填项，再干活），实际打印了："
      add_block "$WORK_ROOT/ex04d.out"
      ok=1
    fi
    if ! grep -q 'DEPLOY_TARGET' "$WORK_ROOT/ex04d.err"; then
      add_reason "${label}：stderr 的报错里应包含 DEPLOY_TARGET，实际 stderr："
      add_block "$WORK_ROOT/ex04d.err"
      ok=1
    fi
  done
  return "$ok"
}

# ---------- 第 5 题 ----------
check_ex05() {
  local f="$SCRIPT_DIR/ex05_release_info.sh" ok=0 rc=0 me out_file built_line
  local d1="$WORK_ROOT/ex05-a" d2="$WORK_ROOT/ex05-b" d3="$WORK_ROOT/ex05-c"
  common_checks "$f" || rc=$?
  if (( rc == 2 )); then return 1; fi
  if (( rc == 1 )); then ok=1; fi

  me="$(id -un)"
  mkdir -p -- "$d1" "$d2" "$d3"

  # 情况 A：全部指定，输出目录带空格
  out_file="$d1/out dir/release-info.txt"
  run_in_dir ex05a "$d1" "$f" APP_NAME="web api" VERSION=2.0.0 OUT_DIR="$d1/out dir"
  expect_success ex05a "APP_NAME=\"web api\" VERSION=2.0.0 OUT_DIR=\"<带空格的目录>\"" || ok=1
  printf 'wrote %s\n' "$out_file" > "$WORK_ROOT/ex05a.expected"
  expect_stdout ex05a "情况 A" || ok=1
  if [[ ! -f "$out_file" ]]; then
    add_reason "情况 A：没有生成 \"<OUT_DIR>/release-info.txt\""
    ok=1
  else
    built_line="$(sed -n '3p' "$out_file")"
    if ! [[ "$built_line" =~ ^built_at=[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]]; then
      add_reason "情况 A：第 3 行应形如 built_at=2026-11-30T10:00:00Z，实际：${built_line}"
      ok=1
    fi
    printf 'app=web api\nversion=2.0.0\nbuilt_at=X\nbuilt_by=%s\n' "$me" > "$WORK_ROOT/ex05a.file.expected"
    sed '3s/.*/built_at=X/' "$out_file" > "$WORK_ROOT/ex05a.file.actual"
    if ! cmp -s "$WORK_ROOT/ex05a.file.expected" "$WORK_ROOT/ex05a.file.actual"; then
      add_reason "情况 A：release-info.txt 内容不对（第 3 行的时间已替换成 X 再比较）。期望："
      add_block "$WORK_ROOT/ex05a.file.expected"
      add_reason "实际："
      add_block "$WORK_ROOT/ex05a.file.actual"
      ok=1
    fi

    # 情况 B：同样参数再跑一次，文件必须被覆盖而不是追加
    run_in_dir ex05b "$d1" "$f" APP_NAME="web api" VERSION=2.0.0 OUT_DIR="$d1/out dir"
    expect_success ex05b "第二次运行（输出目录已存在）" || ok=1
    if [[ "$(awk 'END { print NR }' "$out_file")" != 4 ]]; then
      add_reason "第二次运行后 release-info.txt 不是 4 行：应该用 > 覆盖，而不是 >> 追加"
      ok=1
    fi
  fi

  # 情况 C：只给 APP_NAME，其他走默认值
  run_in_dir ex05c "$d2" "$f" -u VERSION -u OUT_DIR APP_NAME=svc
  expect_success ex05c "只设 APP_NAME=svc（VERSION、OUT_DIR 用默认值）" || ok=1
  printf 'wrote ./out/release-info.txt\n' > "$WORK_ROOT/ex05c.expected"
  expect_stdout ex05c "只设 APP_NAME=svc" || ok=1
  if [[ ! -f "$d2/out/release-info.txt" ]]; then
    add_reason "只设 APP_NAME=svc：没有在当前目录生成 out/release-info.txt"
    ok=1
  elif [[ "$(sed -n '2p' "$d2/out/release-info.txt")" != 'version=0.0.1' ]]; then
    add_reason "只设 APP_NAME=svc：第 2 行应为 version=0.0.1，实际：$(sed -n '2p' "$d2/out/release-info.txt")"
    ok=1
  fi

  # 情况 D / E：APP_NAME 缺失或为空，必须失败且不留任何文件
  local label
  for case_name in unset empty; do
    rm -rf -- "$d3"
    mkdir -p -- "$d3"
    if [[ "$case_name" == unset ]]; then
      label="不设 APP_NAME"
      run_in_dir ex05d "$d3" "$f" -u APP_NAME -u VERSION -u OUT_DIR
    else
      label="APP_NAME 为空字符串"
      run_in_dir ex05d "$d3" "$f" -u VERSION -u OUT_DIR APP_NAME=
    fi
    expect_failure "$label" || ok=1
    if ! grep -q 'APP_NAME' "$WORK_ROOT/ex05d.err"; then
      add_reason "${label}：stderr 的报错里应包含 APP_NAME，实际 stderr："
      add_block "$WORK_ROOT/ex05d.err"
      ok=1
    fi
    if [[ -s "$WORK_ROOT/ex05d.out" ]]; then
      add_reason "${label}：stdout 应该为空，实际打印了："
      add_block "$WORK_ROOT/ex05d.out"
      ok=1
    fi
    if [[ -n "$(ls -A -- "$d3")" ]]; then
      add_reason "${label}：脚本失败前已经创建了文件/目录（$(ls -A -- "$d3")）。先校验，再 mkdir。"
      ok=1
    fi
  done
  return "$ok"
}

# ---------- 主流程 ----------
titles=(
  ""
  "ex01_hello.sh         shebang、严格模式、可执行权限"
  "ex02_variables.sh     变量赋值与 \${} 拼接"
  "ex03_quoting.sh       单引号 / 双引号 / 命令替换"
  "ex04_env_defaults.sh  默认值与必填变量"
  "ex05_release_info.sh  小实战：生成 release-info.txt"
)

passed=0
checked=0
for n in 1 2 3 4 5; do
  if [[ -n "$only" && "$only" != "$n" ]]; then
    continue
  fi
  checked=$((checked + 1))
  : > "$REASON_FILE"
  if "check_ex0${n}"; then
    printf '%s✓%s 第 %s 题  %s\n' "$C_OK" "$C_RST" "$n" "${titles[$n]}"
    passed=$((passed + 1))
  else
    printf '%s✗%s 第 %s 题  %s\n' "$C_BAD" "$C_RST" "$n" "${titles[$n]}"
    cat -- "$REASON_FILE"
  fi
done

printf '\n通过 %s/%s\n' "$passed" "$checked"
if (( passed == checked )); then
  if [[ -z "$only" ]]; then
    printf '%s全部通过。去看 SOLUTION_做完再看.md 对照写法，然后 git add / commit / push。%s\n' "$C_OK" "$C_RST"
  fi
  exit 0
fi
printf '%s按上面的原因逐条修，改完再运行 ./check.sh%s\n' "$C_DIM" "$C_RST"
exit 1
