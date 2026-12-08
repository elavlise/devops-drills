#!/usr/bin/env bash
# =====================================================================
# Day 08 自动检查器
# 用法：在本课文件夹里运行   bash check.sh
# 兼容 macOS 自带的 bash 3.2。练习脚本会用 bash 真实执行并比对输出。
# =====================================================================
set -euo pipefail

cd "$(dirname "$0")"

# ---------- 工具检查 ----------
if ! command -v shellcheck >/dev/null 2>&1; then
  echo "✗ 缺少 shellcheck，先安装再运行检查：" >&2
  echo "    brew install shellcheck" >&2
  exit 1
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/day08-check.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

PASS_COUNT=0
FAIL_COUNT=0
OUT=""
ERR=""
RC=0

ok() {
  printf '  ✓ %s\n' "$1"
  PASS_COUNT=$((PASS_COUNT + 1))
}

bad() {
  printf '  ✗ %s\n' "$1"
  FAIL_COUNT=$((FAIL_COUNT + 1))
}

indent() {
  sed 's/^/        /'
}

show_output() {
  echo "      你的退出码: ${RC}"
  echo "      你的 stdout:"
  if [[ -n "$OUT" ]]; then printf '%s\n' "$OUT" | indent; else echo "        <空>"; fi
  echo "      你的 stderr:"
  if [[ -n "$ERR" ]]; then printf '%s\n' "$ERR" | indent; else echo "        <空>"; fi
}

# run_case <脚本> [参数...]：执行脚本，结果存进 OUT / ERR / RC
run_case() {
  local script="$1"
  shift
  if OUT="$(bash "$script" ${1+"$@"} 2>"$WORK/stderr.txt")"; then
    RC=0
  else
    RC=$?
  fi
  ERR="$(cat "$WORK/stderr.txt")"
}

# has_line <out|err|any> <整行文字>：输出里是否有一整行完全等于该文字
has_line() {
  local text
  case "$1" in
    out) text="$OUT" ;;
    err) text="$ERR" ;;
    *) text="${OUT}
${ERR}" ;;
  esac
  grep -Fxq -- "$2" <<<"$text"
}

stream_name() {
  case "$1" in
    out) echo "stdout" ;;
    err) echo "stderr" ;;
    *) echo "输出" ;;
  esac
}

# expect <描述> <期望退出码> <out|err|any> <期望整行(可为空)> <失败时的修改方向>
expect() {
  local desc="$1" want_rc="$2" stream="$3" want_line="$4" hint="$5"
  if [[ "$RC" -ne "$want_rc" ]]; then
    bad "${desc}：退出码应该是 ${want_rc}，实际是 ${RC}。${hint}"
    show_output
    return 0
  fi
  if [[ -n "$want_line" ]] && ! has_line "$stream" "$want_line"; then
    bad "${desc}：$(stream_name "$stream") 里应该有一整行「${want_line}」（一字不差）。${hint}"
    show_output
    return 0
  fi
  ok "$desc"
}

# expect_usage <描述> <修改方向>：退出码 2，且 stderr 非空
expect_usage() {
  if [[ "$RC" -ne 2 ]]; then
    bad "${1}：退出码应该是 2（用法错误），实际是 ${RC}。${2}"
    show_output
  elif [[ -z "$ERR" ]]; then
    bad "${1}：用法提示应该打印到 stderr（echo \"...\" >&2），但 stderr 是空的。"
    show_output
  else
    ok "$1"
  fi
}

# static_ok <文件>：bash -n + shellcheck。语法错误时返回 1（后面的运行测试跳过）
static_ok() {
  local f="$1"
  if [[ ! -f "$f" ]]; then
    bad "找不到 ${f}。确认你在本课文件夹里运行 check.sh，且没有改文件名。"
    return 1
  fi
  if ! bash -n "$f" 2>"$WORK/syntax.txt"; then
    bad "${f} 有语法错误（bash -n 报错如下，注意看行号），修好语法才能继续测："
    indent <"$WORK/syntax.txt"
    return 1
  fi
  ok "${f} 语法正确（bash -n）"
  if shellcheck "$f" >"$WORK/sc.txt" 2>&1; then
    ok "${f} shellcheck 零警告"
  else
    bad "${f} shellcheck 有警告（要求零警告）。看 SCxxxx 编号，对照 README「shellcheck 会报什么」一节修改："
    indent <"$WORK/sc.txt"
  fi
  return 0
}

# =====================================================================
echo "== 练习 1：ex1_classify.sh =="
F1="ex1_classify.sh"
if [[ -f "$F1" ]] && grep -q '\[\[ *__填这里__' "$F1"; then
  bad "${F1} 里还有没填的 __填这里__（共 $(grep -c '\[\[ *__填这里__' "$F1") 处）。把每一处换成 [[ ]] 里的判断表达式。"
elif static_ok "$F1"; then
  D="$WORK/ex1"
  mkdir -p "$D/mydir"
  echo "hello" >"$D/notes.txt"
  : >"$D/empty.txt"

  run_case "$F1"
  expect_usage "不给参数 → 用法错误" "看 TODO 1：参数个数不等于 1 时要成立，写 \$# -ne 1。"

  run_case "$F1" "$D/notes.txt" "$D/mydir"
  expect_usage "给 2 个参数 → 用法错误" "看 TODO 1：是「不等于 1」，不是「等于 0」。"

  run_case "$F1" "$D/mydir"
  expect "目录" 0 out "目录: $D/mydir" "看 TODO 2（不存在要用 ! -e，别用 ! -f）和 TODO 3（目录用 -d）。"

  run_case "$F1" "$D/notes.txt"
  expect "非空文件" 0 out "文件: $D/notes.txt" "看 TODO 4：普通文件用 -f，非空用 -s，中间用 && 连起来。"

  run_case "$F1" "$D/empty.txt"
  expect "空文件" 0 out "空文件: $D/empty.txt" "看 TODO 4：空文件不能命中「文件」分支，-s 判断的是「大小大于 0」。"

  run_case "$F1" "$D/no-such-thing"
  expect "不存在的路径" 1 err "不存在: $D/no-such-thing" "看 TODO 2：路径不存在时要成立，写 ! -e \"\$target\"。"
fi

# =====================================================================
echo
echo "== 练习 2：ex2_deploy_guard.sh =="
F2="ex2_deploy_guard.sh"
if static_ok "$F2"; then
  run_case "$F2"
  expect_usage "不给参数 → 用法错误" "BUG 1：用法错误要 exit 2，exit 0 等于告诉 CI「成功了」。"

  run_case "$F2" dev 3
  expect "dev 3 → 通过" 0 out "OK: 部署 dev，副本数 3" "正常参数应该通过，检查各个 if 的条件。"

  run_case "$F2" staging 9
  expect "staging 9 → 通过" 0 out "OK: 部署 staging，副本数 9" "BUG 3：> 在 [[ ]] 里是按字典序比较字符串，\"9\" > \"10\" 为真。数字比较要用 -gt。"

  run_case "$F2" staging 11
  expect "staging 11 → 拦截" 1 err "ERROR: 副本数不能超过 10" "BUG 3：超过 10 要被拦下，用 -gt 10。"

  run_case "$F2" dev 1
  expect "dev 1 → 通过" 0 out "OK: 部署 dev，副本数 1" "BUG 4：「prod 并且 副本数<2」才拦截，两个条件要「同时」成立，用 && 而不是 ||。"

  run_case "$F2" prod 1
  expect "prod 1 → 拦截" 1 err "ERROR: prod 环境至少需要 2 个副本" "BUG 4：prod 且副本数小于 2 时必须拦下。"

  run_case "$F2" prod 2
  expect "prod 2 → 通过" 0 out "OK: 部署 prod，副本数 2" "prod 有 2 个副本是合法的。"

  run_case "$F2" dev 0
  expect "dev 0 → 拦截" 1 err "ERROR: 副本数必须 >= 1" "BUG 2：副本数小于 1 要被拦下（-lt 1）。"

  run_case "$F2" test 3
  expect "test 3 → 未知环境" 1 err "ERROR: 未知环境 test" "case 那段本来是对的，别改坏了。"
fi

# =====================================================================
echo
echo "== 练习 3：ex3_preflight.sh =="
F3="ex3_preflight.sh"
if static_ok "$F3"; then
  D="$WORK/ex3"

  mkdir -p "$D/good"
  echo "port=8080" >"$D/good/app.conf"
  printf '#!/usr/bin/env bash\necho run\n' >"$D/good/run.sh"
  chmod 755 "$D/good/run.sh"

  mkdir -p "$D/bad"
  : >"$D/bad/app.conf"
  printf '#!/usr/bin/env bash\necho run\n' >"$D/bad/run.sh"
  chmod 644 "$D/bad/run.sh"

  mkdir -p "$D/noconf"
  printf '#!/usr/bin/env bash\necho run\n' >"$D/noconf/run.sh"
  chmod 755 "$D/noconf/run.sh"

  run_case "$F3"
  expect_usage "不给参数 → 用法错误" "第 1 步本来已写好，别改坏了。"

  run_case "$F3" "$D/not-here"
  expect "目录不存在 → 立即失败" 1 any "FAIL: 目录不存在: $D/not-here" "第 2 步：用 [[ ! -d \"\$app_dir\" ]] 判断，成立时 echo 到 stderr 再 exit 1。"

  run_case "$F3" "$D/good"
  expect "全部合格 → app.conf 通过" 0 out "PASS: app.conf" "第 3 步：app.conf 存在且非空时打印 PASS。用 -s 判断。第 6 步：全部通过要 exit 0。"
  expect "全部合格 → run.sh 通过" 0 out "PASS: run.sh 可执行" "第 4 步：run.sh 可执行时打印 PASS。用 -x 判断。"
  expect "全部合格 → 汇总" 0 out "预检通过" "第 6 步：[[ \"\$ok\" == true ]] 成立时打印「预检通过」并 exit 0。"

  run_case "$F3" "$D/bad"
  expect "空 app.conf → 报 FAIL" 1 out "FAIL: app.conf 不存在或为空" "第 3 步：空文件也算失败（-s 为假），else 分支要打印 FAIL 并 ok=false；第 6 步失败要 exit 1。"
  expect "run.sh 无执行权限 → 报 FAIL（两个问题都要报出来）" 1 out "FAIL: run.sh 不存在或不可执行" "第 4 步：要把所有检查跑完，不能在第 3 步失败时就 exit。"
  expect "有失败 → 汇总" 1 out "预检失败" "第 6 步：ok 不是 true 时打印「预检失败」并 exit 1。"

  run_case "$F3" "$D/noconf"
  expect "缺 app.conf → 报 FAIL" 1 out "FAIL: app.conf 不存在或为空" "第 3 步：文件不存在时 -s 也为假，会走 else。"
  expect "缺 app.conf 但 run.sh 正常 → run.sh 仍报 PASS" 1 out "PASS: run.sh 可执行" "第 4 步不能受第 3 步结果影响，每个检查各自独立。"
fi

# =====================================================================
echo
TOTAL=$((PASS_COUNT + FAIL_COUNT))
if [[ "$FAIL_COUNT" -eq 0 ]]; then
  echo "全部通过：${PASS_COUNT}/${TOTAL}。可以去看 SOLUTION_做完再看.md 对答案了。"
  exit 0
else
  echo "未通过：${FAIL_COUNT} 项失败，${PASS_COUNT}/${TOTAL} 项通过。从上往下按 ✗ 的提示一个个修。"
  exit 1
fi
