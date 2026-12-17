#!/usr/bin/env bash
# Day 14 自动检查：Shell 第 3 课 · 循环与逐行读文件
# 用法：在本课文件夹里运行  bash check.sh   （或 chmod +x check.sh 后 ./check.sh）
# 兼容 macOS 自带的 bash 3.2。
set -euo pipefail
cd "$(dirname "$0")"

# ---------- 工具检查 ----------
have() { command -v "$1" >/dev/null 2>&1; }

if ! have shellcheck; then
  printf '✗ 缺少 shellcheck。安装：brew install shellcheck\n' >&2
  exit 1
fi

# 找一个能给脚本设时限的办法（防止死循环把检查器卡住）
TIMEOUT_MODE="none"
if have timeout; then
  TIMEOUT_MODE="timeout"
elif have gtimeout; then
  TIMEOUT_MODE="gtimeout"
elif have perl; then
  TIMEOUT_MODE="perl"
else
  printf '提示：没有 timeout/gtimeout/perl，无法限制运行时间。死循环时请按 Ctrl+C。\n'
  printf '      可安装：brew install coreutils\n'
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

pass=0
fail=0
ok()  { printf '  ✓ %s\n' "$1"; }
bad() { printf '  ✗ %s\n' "$1"; }

# run_limited <工作目录> <脚本文件名> <输出文件>
# 在指定目录里运行脚本，最多 5 秒、最多 200KB 输出。
# 返回脚本退出码；超时返回 124；输出过多（多半是死循环）返回 141。
run_limited() {
  local dir=$1 script=$2 out=$3 rc
  set +e
  case "$TIMEOUT_MODE" in
    timeout|gtimeout)
      (cd "$dir" && "$TIMEOUT_MODE" 5 bash "$script") 2>&1 | head -c 200000 >"$out"
      rc=${PIPESTATUS[0]}
      ;;
    perl)
      # 外层 { } 2>/dev/null 只是为了屏蔽 bash 自己打印的 "Alarm clock" 提示
      { (cd "$dir" && perl -e 'alarm shift @ARGV; exec @ARGV or die "exec failed: $!\n"' 5 bash "$script") 2>&1 | head -c 200000 >"$out"; } 2>/dev/null
      rc=${PIPESTATUS[0]}
      if [ "$rc" -eq 142 ]; then rc=124; fi
      ;;
    *)
      (cd "$dir" && bash "$script") >"$out" 2>&1
      rc=$?
      ;;
  esac
  set -e
  return "$rc"
}

# explain_rc <退出码>：把非 0 退出码翻译成人话
explain_rc() {
  case "$1" in
    124) bad "运行超过 5 秒被强制停止 → 多半是死循环：while 的条件永远为真，或者计数器没有变化" ;;
    141) bad "输出超过 200KB 被截断 → 多半是死循环在不停打印：检查 while 循环里计数器有没有改变" ;;
    *)   bad "脚本退出码是 $1（不是 0）→ 看下面的输出找报错；如果用了 ((x++))，在 x=0 时它会让 set -e 直接退出脚本" ;;
  esac
}

# code_lines <文件>：去掉注释行之后的代码，用来检查写法
code_lines() { grep -v '^[[:space:]]*#' "$1" || true; }

# check_static <文件>：语法 + shellcheck，失败返回 1
check_static() {
  local f=$1
  if ! bash -n "$f" 2>"$tmp/syntax.txt"; then
    bad "语法错误（bash -n 没通过）："
    sed 's/^/      /' "$tmp/syntax.txt"
    return 1
  fi
  if ! shellcheck "$f" >"$tmp/sc.txt" 2>&1; then
    bad "shellcheck 有警告（要求零警告）："
    sed 's/^/      /' "$tmp/sc.txt"
    printf '      常见原因：SC2162 = read 没加 -r；SC2013 = 用 for 读文件行；SC2086 = 变量没加双引号；SC2034 = 变量定义了但没用到（多半是 TODO 还没写完）\n'
    return 1
  fi
  ok "语法检查 + shellcheck 零警告"
  return 0
}

# compare_output <期望文件> <实际文件> <题目说明>
compare_output() {
  local expected=$1 actual=$2 label=$3
  if diff -u "$expected" "$actual" >"$tmp/diff.txt" 2>&1; then
    ok "$label 输出完全正确"
    return 0
  fi
  bad "$label 输出不对。下面 - 开头是期望的行，+ 开头是你的输出："
  sed -n '3,40p' "$tmp/diff.txt" | sed 's/^/      /'
  return 1
}

# ============================== 练习 1 ==============================
printf '\n[练习 1] ex1_for.sh —— for / while 循环填空\n'
ex1_ok=1
if check_static ex1_for.sh; then
  code_lines ex1_for.sh >"$tmp/ex1_code.txt"
  for_count=$(grep -cE '^[[:space:]]*for[[:space:]]' "$tmp/ex1_code.txt" || true)
  if [ "$for_count" -lt 3 ]; then
    bad "只找到 $for_count 个 for 循环，需要 3 个（TODO 1、2、3 各一个）"
    ex1_ok=0
  fi
  if ! grep -qE '^[[:space:]]*while[[:space:]]' "$tmp/ex1_code.txt"; then
    bad "没找到 while 循环（TODO 4a）"
    ex1_ok=0
  fi
  if grep -qE '\{1\.\.3\}' "$tmp/ex1_code.txt"; then :; else
    bad "TODO 2 要求用 {1..3}，没找到"
    ex1_ok=0
  fi
  if grep -qE 'data/logs/\*\.log' "$tmp/ex1_code.txt"; then :; else
    bad "TODO 3 要求用通配符 data/logs/*.log，没找到"
    ex1_ok=0
  fi
  if grep -qE 'deploy -> dev|attempt 1/3|T-3|log: data/logs/app\.log' "$tmp/ex1_code.txt"; then
    bad "代码里出现了写死的输出内容（比如 \"deploy -> dev\"、\"T-3\"），必须让循环生成"
    ex1_ok=0
  fi
  if grep -qE '\(\([[:space:]]*[A-Za-z_]+[[:space:]]*(\+\+|--)' "$tmp/ex1_code.txt"; then
    bad "用了 ((n--)) / ((n++))，按要求改成 n=\$((n - 1))（原因见 README「常见坑」）"
    ex1_ok=0
  fi
  cat >"$tmp/ex1_expected.txt" <<'EOF'
deploy -> dev
deploy -> staging
deploy -> prod
attempt 1/3
attempt 2/3
attempt 3/3
log: data/logs/app.log
log: data/logs/db.log
T-3
T-2
T-1
liftoff
EOF
  if run_limited "$PWD" ex1_for.sh "$tmp/ex1_out.txt"; then
    compare_output "$tmp/ex1_expected.txt" "$tmp/ex1_out.txt" "练习 1" || ex1_ok=0
  else
    explain_rc "$?"
    sed -n '1,10p' "$tmp/ex1_out.txt" | sed 's/^/      /'
    ex1_ok=0
  fi
else
  ex1_ok=0
fi
if [ "$ex1_ok" -eq 1 ]; then pass=$((pass + 1)); printf '  ==> 练习 1 通过\n'; else fail=$((fail + 1)); printf '  ==> 练习 1 未通过\n'; fi

# ============================== 练习 2 ==============================
printf '\n[练习 2] ex2_fix.sh —— 改错：带行号打印 YAML\n'
ex2_ok=1
if check_static ex2_fix.sh; then
  code_lines ex2_fix.sh >"$tmp/ex2_code.txt"
  if ! grep -qE 'IFS=[[:space:]]+read[[:space:]]+-r' "$tmp/ex2_code.txt" && ! grep -qE "IFS=(''|\"\")[[:space:]]+read[[:space:]]+-r" "$tmp/ex2_code.txt"; then
    bad "BUG 1 没改对：逐行读文件的标准写法是  while IFS= read -r line; do"
    ex2_ok=0
  fi
  if grep -qE '\(\([[:space:]]*[A-Za-z_]+[[:space:]]*(\+\+|--)' "$tmp/ex2_code.txt"; then
    bad "BUG 2 没改：((n++)) 在 n=0 时返回失败，set -e 会直接退出。改成 n=\$((n + 1))"
    ex2_ok=0
  fi
  if grep -qE '^[[:space:]]*break[[:space:]]*$' "$tmp/ex2_code.txt"; then
    bad "BUG 3 没改：遇到空行应该 continue（跳过本行继续），不是 break（结束循环）"
    ex2_ok=0
  fi
  cat >"$tmp/ex2_expected.txt" <<'EOF'
1| app:
2|   name: web
3|   log_path: C:\data\logs
5| # replicas
6| replicas: 3
total: 6 lines, 5 printed
EOF
  if run_limited "$PWD" ex2_fix.sh "$tmp/ex2_out.txt"; then
    compare_output "$tmp/ex2_expected.txt" "$tmp/ex2_out.txt" "练习 2" || ex2_ok=0
  else
    explain_rc "$?"
    sed -n '1,10p' "$tmp/ex2_out.txt" | sed 's/^/      /'
    ex2_ok=0
  fi
  # 隐藏测试：换一份 YAML
  mkdir -p "$tmp/ex2/data"
  cp ex2_fix.sh "$tmp/ex2/"
  printf 'root:\n    child: "a\\b"\n\n  x: 1\n' >"$tmp/ex2/data/config.yaml"
  cat >"$tmp/ex2_hidden_expected.txt" <<'EOF'
1| root:
2|     child: "a\b"
4|   x: 1
total: 4 lines, 3 printed
EOF
  if run_limited "$tmp/ex2" ex2_fix.sh "$tmp/ex2_hidden_out.txt"; then
    compare_output "$tmp/ex2_hidden_expected.txt" "$tmp/ex2_hidden_out.txt" "练习 2 隐藏测试（换了一份 YAML）" || ex2_ok=0
  else
    rc=$?
    bad "隐藏测试（换了一份 YAML）运行失败："
    explain_rc "$rc"
    ex2_ok=0
  fi
else
  ex2_ok=0
fi
if [ "$ex2_ok" -eq 1 ]; then pass=$((pass + 1)); printf '  ==> 练习 2 通过\n'; else fail=$((fail + 1)); printf '  ==> 练习 2 未通过\n'; fi

# ============================== 练习 3 ==============================
printf '\n[练习 3] ex3_services.sh —— 读 CSV 生成服务报告\n'
ex3_ok=1
if check_static ex3_services.sh; then
  code_lines ex3_services.sh >"$tmp/ex3_code.txt"
  if ! grep -qE "^[[:space:]]*while[[:space:]]+IFS=(','|\",\"|,)[[:space:]]+read[[:space:]]+-r" "$tmp/ex3_code.txt"; then
    bad "TODO 1 要求写成  while IFS=',' read -r name port state; do"
    ex3_ok=0
  fi
  if ! grep -qE '^[[:space:]]*done[[:space:]]*<' "$tmp/ex3_code.txt"; then
    bad "TODO 5 要求写成  done < \"\$input\""
    ex3_ok=0
  fi
  if grep -qE '\(\([[:space:]]*[A-Za-z_]+[[:space:]]*(\+\+|--)' "$tmp/ex3_code.txt"; then
    bad "用了 ((x++))，按要求改成 x=\$((x + 1))"
    ex3_ok=0
  fi
  cat >"$tmp/ex3_expected.txt" <<'EOF'
[ON ] web:8080
[OFF] api
[ON ] worker:7000
[OFF] cache
enabled: 2/4
EOF
  if run_limited "$PWD" ex3_services.sh "$tmp/ex3_out.txt"; then
    if ! compare_output "$tmp/ex3_expected.txt" "$tmp/ex3_out.txt" "练习 3"; then
      ex3_ok=0
      if grep -q 'legacy' "$tmp/ex3_out.txt"; then
        printf "      提示：输出里有 legacy → 以 # 开头的注释行没跳过，条件写成 \"\$name\" == \"#\"*\n"
      fi
      if grep -qE '^\[(ON |OFF)\] name' "$tmp/ex3_out.txt"; then
        printf '      提示：输出里有表头 name → 没跳过表头行\n'
      fi
    fi
  else
    explain_rc "$?"
    sed -n '1,10p' "$tmp/ex3_out.txt" | sed 's/^/      /'
    ex3_ok=0
  fi
  # 隐藏测试：换一份 CSV
  mkdir -p "$tmp/ex3/data"
  cp ex3_services.sh "$tmp/ex3/"
  printf 'name,port,state\n# old,1,yes\ndb,5432,yes\n\nqueue,5672,no\nproxy,443,yes\n' >"$tmp/ex3/data/services.csv"
  cat >"$tmp/ex3_hidden_expected.txt" <<'EOF'
[ON ] db:5432
[OFF] queue
[ON ] proxy:443
enabled: 2/3
EOF
  if run_limited "$tmp/ex3" ex3_services.sh "$tmp/ex3_hidden_out.txt"; then
    compare_output "$tmp/ex3_hidden_expected.txt" "$tmp/ex3_hidden_out.txt" "练习 3 隐藏测试（换了一份 CSV）" || ex3_ok=0
  else
    rc=$?
    bad "隐藏测试（换了一份 CSV）运行失败："
    explain_rc "$rc"
    ex3_ok=0
  fi
else
  ex3_ok=0
fi
if [ "$ex3_ok" -eq 1 ]; then pass=$((pass + 1)); printf '  ==> 练习 3 通过\n'; else fail=$((fail + 1)); printf '  ==> 练习 3 未通过\n'; fi

# ============================== 汇总 ==============================
printf '\n结果：通过 %d/3' "$pass"
if [ "$fail" -eq 0 ]; then
  printf '  —— 全部通过。去看 SOLUTION_做完再看.md 对照，然后 commit。\n'
  exit 0
fi
printf '  —— 还有 %d 题没过，按上面 ✗ 的提示改。\n' "$fail"
exit 1
