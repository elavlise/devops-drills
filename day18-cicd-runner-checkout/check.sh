#!/usr/bin/env bash
# Day 18 自动检查 · CI/CD 第 3 课：runner、checkout 与运行脚本
#
# 用法（在 devops-drills 仓库根目录）：
#   bash day18-cicd-runner-checkout/check.sh
#
# 兼容 macOS 自带的 bash 3.2。

set -euo pipefail

LESSON_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$LESSON_DIR/.." && pwd)"
LESSON="day18-cicd-runner-checkout"
WF_DIR="$REPO_ROOT/.github/workflows"
EX1="$WF_DIR/day18-ex1-runner.yml"
EX2="$WF_DIR/day18-ex2-fix.yml"
EX3_WF="$WF_DIR/day18-ex3-site-ci.yml"
EX3_DIR="$LESSON_DIR/ex3"
EX3_SH="$EX3_DIR/ci/check-site.sh"
EX3_SH_REL="$LESSON/ex3/ci/check-site.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

CUR_FAIL=0
PASSED=0

ok()   { printf '  ✓ %s\n' "$1"; }
bad()  { printf '  ✗ %s\n' "$1"; CUR_FAIL=1; }
info() { printf '  · %s\n' "$1"; }

need() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "缺少工具：$1。请先安装：brew install $2" >&2
    exit 2
  fi
}

# 把注释行替换成空行（保留行号），结果写到 $2
strip_comments() {
  sed 's/^[[:space:]]*#.*$//' "$1" > "$2"
}

# 在去掉注释的文件里，返回第一个包含固定字符串的行号；找不到返回 0
first_line() {
  local n
  n="$(grep -n -F -- "$2" "$1" | head -n 1 | cut -d: -f1 || true)"
  echo "${n:-0}"
}

# 去掉注释的文件里是否有一行匹配扩展正则
has_re() {
  grep -Eq -- "$2" "$1"
}

# 第 $2 行之后的第一个非空行
next_code_line() {
  awk -v n="$2" 'NR > n && NF > 0 { print; exit }' "$1"
}

# 取出某个 step（按 name）的多行 run: | 内容，去掉公共缩进；找不到就输出空
extract_block() {
  awk -v name="$2" '
    found == 0 && index($0, "name: " name) > 0 { found = 1; next }
    found == 1 && $0 ~ /^[[:space:]]*run:[[:space:]]*\|[[:space:]]*$/ {
      match($0, /^[[:space:]]*/); base = RLENGTH; found = 2; next
    }
    found == 1 && $0 ~ /^[[:space:]]*- / { exit }
    found == 2 {
      if (NF == 0) { print ""; next }
      match($0, /^[[:space:]]*/)
      if (RLENGTH <= base) exit
      if (ind == "") ind = RLENGTH
      print substr($0, ind + 1)
    }
  ' "$1"
}

# 对单个 workflow 跑 actionlint；失败时把输出缩进打印出来
run_actionlint() {
  local rel="$1"
  if (cd "$REPO_ROOT" && actionlint "$rel") > "$TMP/al.out" 2>&1; then
    ok "actionlint 零报错（含 shellcheck 对 run 脚本的检查）"
  else
    bad "actionlint 报错（见下方）。先把这些修掉，YAML 写错时后面的检查也不可信："
    sed 's/^/      /' "$TMP/al.out"
  fi
}

check_runs_on() {
  local f="$1" label="$2"
  if has_re "$f" '^[[:space:]]*runs-on:[[:space:]]*["'"'"']?ubuntu-24\.04["'"'"']?[[:space:]]*$'; then
    ok "$label：runs-on 是 ubuntu-24.04"
  elif has_re "$f" 'runs-on:[[:space:]]*ubuntu-latest'; then
    bad "$label：用了 ubuntu-latest。它会在某天悄悄换大版本，改成写死的 ubuntu-24.04（README 第 1 节）"
  else
    bad "$label：没找到 runs-on: ubuntu-24.04。在 job 里、和 steps: 同一级缩进写上（README 第 1 节）"
  fi
}

check_checkout() {
  local f="$1" label="$2"
  if has_re "$f" 'uses:[[:space:]]*actions/checkout@v[56][[:space:]]*$'; then
    ok "$label：用了 actions/checkout@v6（或 v5）"
    return 0
  elif has_re "$f" 'uses:[[:space:]]*actions/checkout@v[1-4]'; then
    bad "$label：checkout 版本太旧（v4 及以下跑在已弃用的 Node 20 上），改成 @v6（README 第 2 节）"
  else
    bad "$label：没找到 checkout 步骤。写法：uses: actions/checkout@v6（README 第 2 节）"
  fi
  return 1
}

need actionlint actionlint
need shellcheck shellcheck

if [[ ! -d "$WF_DIR" ]]; then
  echo "找不到 $WF_DIR。" >&2
  echo "请确认是在 devops-drills 仓库根目录 unzip 的（zip 里的 .github 目录要落在仓库根目录）。" >&2
  exit 2
fi

# ───────────────────────── 练习 1 ─────────────────────────
echo "练习 1：.github/workflows/day18-ex1-runner.yml"
CUR_FAIL=0
if [[ ! -f "$EX1" ]]; then
  bad "文件不存在。确认 zip 是在仓库根目录解压的，隐藏目录用 ls -a 才看得到"
else
  S1="$TMP/ex1.yml"
  strip_comments "$EX1" "$S1"
  run_actionlint ".github/workflows/day18-ex1-runner.yml"
  check_runs_on "$S1" "TODO 1"

  if check_checkout "$S1" "TODO 2"; then
    co_line="$(first_line "$S1" "actions/checkout@")"
    before_line="$(first_line "$S1" "name: Before checkout")"
    after_line="$(first_line "$S1" "name: After checkout")"
    if [[ "$co_line" -gt "$before_line" && "$co_line" -lt "$after_line" ]]; then
      ok "TODO 2：checkout 位于 \"Before checkout\" 和 \"After checkout\" 之间"
    else
      bad "TODO 2：checkout 要放在 \"Before checkout\" 之后、\"After checkout\" 之前（第一步是故意演示空工作区的）"
    fi
  fi

  after_line="$(first_line "$S1" "name: After checkout")"
  if [[ "$after_line" -eq 0 ]]; then
    bad "TODO 3：找不到 \"After checkout\" 这个步骤，别改它的 name"
  elif ! grep -Eq '^[[:space:]]*run:[[:space:]]*\|[[:space:]]*$' <<< "$(next_code_line "$S1" "$after_line")"; then
    bad "TODO 3：\"After checkout\" 的下一行应该是 run: |（多行命令必须写 |，README 第 3 节）"
  else
    extract_block "$S1" "After checkout" > "$TMP/ex1-after.sh"
    if ! grep -Eq '^pwd[[:space:]]*$' "$TMP/ex1-after.sh"; then
      bad "TODO 3：多行 run 里缺少单独一行的 pwd"
    elif ! grep -Eq '^ls[[:space:]]+-la[[:space:]]*$' "$TMP/ex1-after.sh"; then
      bad "TODO 3：多行 run 里缺少单独一行的 ls -la"
    elif ! grep -Eq '^head[[:space:]]+(-n[[:space:]]*5|-5)[[:space:]]+day18-cicd-runner-checkout/README\.md[[:space:]]*$' "$TMP/ex1-after.sh"; then
      bad "TODO 3：第三条命令应是 head -n 5 day18-cicd-runner-checkout/README.md（路径相对于仓库根目录）"
    elif ! (cd "$REPO_ROOT" && bash -eo pipefail "$TMP/ex1-after.sh") > "$TMP/ex1-after.out" 2>&1; then
      bad "TODO 3：在仓库根目录实际执行这 3 条命令失败了，输出："
      sed 's/^/      /' "$TMP/ex1-after.out"
    elif ! grep -q 'Day 18/90' "$TMP/ex1-after.out"; then
      bad "TODO 3：执行后没看到 README 的标题行，检查 head 的文件路径"
    else
      ok "TODO 3：多行 run 实际执行成功，输出了 README 前 5 行"
    fi
  fi

  info_line="$(first_line "$S1" "name: Runner info")"
  if [[ "$info_line" -eq 0 ]]; then
    bad "TODO 4：找不到 \"Runner info\" 这个步骤，别改它的 name"
  else
    run_line="$(next_code_line "$S1" "$info_line")"
    if ! grep -Eq '^[[:space:]]*run:[[:space:]]*[^|[:space:]]' <<< "$run_line"; then
      bad "TODO 4：\"Runner info\" 的下一行应该是单行的 run: <命令>"
    else
      printf '%s\n' "$run_line" | sed 's/^[[:space:]]*run:[[:space:]]*//' > "$TMP/ex1-info.sh"
      if grep -q ': ' "$TMP/ex1-info.sh"; then
        bad "TODO 4：单行 run 的命令里有「冒号+空格」，YAML 会把它当成键值对、整个 workflow 语法错误。按题目输出 Runner OS is ...（README 第 3 节）"
      elif ! grep -q 'RUNNER_OS' "$TMP/ex1-info.sh"; then
        bad "TODO 4：命令里要用环境变量 RUNNER_OS 取操作系统，不能写死 Linux"
      else
        got="$(RUNNER_OS=Linux bash -eo pipefail "$TMP/ex1-info.sh" 2>&1 || true)"
        if [[ "$got" == "Runner OS is Linux" ]]; then
          ok "TODO 4：模拟 RUNNER_OS=Linux 执行，输出正好是 \"Runner OS is Linux\""
        else
          bad "TODO 4：模拟 RUNNER_OS=Linux 执行，期望输出 \"Runner OS is Linux\"，实际是 \"$got\""
        fi
      fi
    fi
  fi
fi
if [[ "$CUR_FAIL" -eq 0 ]]; then echo "  → 练习 1 ✓ 通过"; PASSED=$((PASSED + 1)); else echo "  → 练习 1 ✗ 未通过"; fi
echo

# ───────────────────────── 练习 2 ─────────────────────────
echo "练习 2：.github/workflows/day18-ex2-fix.yml"
CUR_FAIL=0
if [[ ! -f "$EX2" ]]; then
  bad "文件不存在。确认 zip 是在仓库根目录解压的"
else
  S2="$TMP/ex2.yml"
  strip_comments "$EX2" "$S2"
  run_actionlint ".github/workflows/day18-ex2-fix.yml"
  check_runs_on "$S2" "BUG 1"

  show_line="$(first_line "$S2" "name: Show lesson files")"
  co_line="$(first_line "$S2" "actions/checkout@")"
  if [[ "$show_line" -eq 0 || "$co_line" -eq 0 ]]; then
    bad "BUG 2：\"Show lesson files\" 或 Checkout 步骤不见了。不要删步骤，只调整顺序"
  elif [[ "$co_line" -lt "$show_line" ]]; then
    ok "BUG 2：Checkout 在 \"Show lesson files\" 之前"
  else
    bad "BUG 2：Checkout 还在 \"Show lesson files\" 后面。把整个 Checkout 步骤（name + uses 两行）挪到最前面"
  fi
  if [[ "$show_line" -gt 0 ]] && ! has_re "$S2" 'run:[[:space:]]*ls[[:space:]]+day18-cicd-runner-checkout'; then
    bad "BUG 2：\"Show lesson files\" 的命令被改掉了，应保持 ls day18-cicd-runner-checkout"
  fi

  two_line="$(first_line "$S2" "name: Two commands")"
  if [[ "$two_line" -eq 0 ]]; then
    bad "BUG 3：找不到 \"Two commands\" 步骤，别改它的 name"
  elif ! grep -Eq '^[[:space:]]*run:[[:space:]]*\|[[:space:]]*$' <<< "$(next_code_line "$S2" "$two_line")"; then
    bad "BUG 3：两条命令仍会被 YAML 折成一行。多行命令要写 run: |（README 第 3 节）"
  else
    extract_block "$S2" "Two commands" > "$TMP/ex2-two.sh"
    got="$(GITHUB_SHA=abc123 GITHUB_REF_NAME=main bash -eo pipefail "$TMP/ex2-two.sh" 2>&1 || true)"
    expected="$(printf 'sha=abc123\nref=main')"
    if [[ "$got" == "$expected" ]]; then
      ok "BUG 3：模拟执行，两条 echo 各输出一行"
    else
      bad "BUG 3：模拟执行（GITHUB_SHA=abc123 GITHUB_REF_NAME=main）期望两行 \"sha=abc123\" / \"ref=main\"，实际："
      printf '%s\n' "$got" | sed 's/^/      /'
    fi
  fi

  if has_re "$S2" 'run:[[:space:]]*echo[[:space:]]+"[^"]*\$\{?GITHUB_WORKSPACE\}?[^"]*"[[:space:]]*$'; then
    ok "BUG 4：\$GITHUB_WORKSPACE 在双引号里"
  else
    bad "BUG 4：\"Workspace\" 步骤里的 \$GITHUB_WORKSPACE 要放进双引号，例如 echo \"Workspace is ...\"（Shell 第 1 课）"
  fi
fi
if [[ "$CUR_FAIL" -eq 0 ]]; then echo "  → 练习 2 ✓ 通过"; PASSED=$((PASSED + 1)); else echo "  → 练习 2 ✗ 未通过"; fi
echo

# ───────────────────────── 练习 3 ─────────────────────────
echo "练习 3：$EX3_SH_REL ＋ .github/workflows/day18-ex3-site-ci.yml"
CUR_FAIL=0

# --- 3a：脚本 ---
if [[ ! -f "$EX3_SH" ]]; then
  bad "脚本 $EX3_SH_REL 不存在"
else
  if [[ -x "$EX3_SH" ]]; then
    ok "TODO 0：脚本有可执行权限"
  else
    bad "TODO 0：脚本没有可执行权限，CI 里会 Permission denied（exit 126）。执行：chmod +x $EX3_SH_REL"
  fi
  if git -C "$REPO_ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    mode="$(git -C "$REPO_ROOT" ls-files -s -- "$EX3_SH_REL" | cut -c1-6 || true)"
    if [[ -z "$mode" ]]; then
      info "TODO 0：脚本还没 git add。commit 前用 git ls-files -s $EX3_SH_REL 确认开头是 100755"
    elif [[ "$mode" == "100755" ]]; then
      ok "TODO 0：git 里记录的模式是 100755，runner checkout 出来也可执行"
    else
      bad "TODO 0：git 里记录的模式是 $mode，runner 上不可执行。chmod +x 之后再 git add $EX3_SH_REL"
    fi
  fi

  if ! bash -n "$EX3_SH" 2> "$TMP/bashn.out"; then
    bad "脚本有语法错误（bash -n）："
    sed 's/^/      /' "$TMP/bashn.out"
  elif ! shellcheck "$EX3_SH" > "$TMP/sc.out" 2>&1; then
    bad "shellcheck 有警告（要求零警告）："
    sed 's/^/      /' "$TMP/sc.out"
  else
    ok "脚本通过 bash -n 和 shellcheck"

    # 情况 1：正常站点
    set +e
    (cd "$EX3_DIR" && bash ./ci/check-site.sh site) > "$TMP/o1" 2> "$TMP/e1"
    rc=$?
    set -e
    if [[ "$rc" -eq 0 ]] && grep -q '^OK: site/index.html 检查通过$' "$TMP/o1"; then
      ok "正常页面：退出码 0，打印 OK: site/index.html 检查通过"
    else
      bad "正常页面：期望退出码 0 并打印 \"OK: site/index.html 检查通过\"，实际退出码 $rc，stdout/stderr："
      sed 's/^/      /' "$TMP/o1" "$TMP/e1"
    fi

    # 情况 2：目录不存在
    set +e
    (cd "$EX3_DIR" && bash ./ci/check-site.sh no-such-dir) > "$TMP/o2" 2> "$TMP/e2"
    rc=$?
    set -e
    if [[ "$rc" -ne 1 ]]; then
      bad "TODO 1：检查不存在的目录 no-such-dir，期望退出码 1，实际 $rc"
    elif [[ -s "$TMP/o2" ]]; then
      bad "TODO 1：失败时 stdout 必须为空——错误信息要用 >&2 写到 stderr（README 第 6 节）"
    elif ! grep -q 'ERROR: 找不到 no-such-dir/index.html' "$TMP/e2"; then
      bad "TODO 1：stderr 里应有 \"ERROR: 找不到 no-such-dir/index.html\"，实际：$(cat "$TMP/e2")"
    else
      ok "TODO 1：文件不存在 → 退出码 1，错误信息在 stderr"
    fi

    # 情况 3：没有 <title>
    mkdir -p "$TMP/notitle"
    printf '<html>\n<body>no title here</body>\n</html>\n' > "$TMP/notitle/index.html"
    set +e
    (cd "$EX3_DIR" && bash ./ci/check-site.sh "$TMP/notitle") > "$TMP/o3" 2> "$TMP/e3"
    rc=$?
    set -e
    if [[ "$rc" -ne 1 ]]; then
      bad "TODO 2：页面缺 <title> 时期望退出码 1，实际 $rc"
    elif [[ -s "$TMP/o3" ]]; then
      bad "TODO 2：失败时 stdout 必须为空——错误信息要用 >&2 写到 stderr"
    elif ! grep -q "ERROR: $TMP/notitle/index.html 缺少 <title>" "$TMP/e3"; then
      bad "TODO 2：stderr 里应有 \"ERROR: <文件路径> 缺少 <title>\"，实际：$(cat "$TMP/e3")"
    else
      ok "TODO 2：缺 <title> → 退出码 1，错误信息在 stderr"
    fi
  fi
fi

# --- 3b：workflow ---
if [[ ! -f "$EX3_WF" ]]; then
  bad "workflow 文件不存在"
else
  S3="$TMP/ex3.yml"
  strip_comments "$EX3_WF" "$S3"
  run_actionlint ".github/workflows/day18-ex3-site-ci.yml"

  if ! has_re "$S3" '^defaults:[[:space:]]*$'; then
    bad "TODO 1：没找到顶层的 defaults:（顶格写，和 jobs: 对齐，README 第 3 节）"
  elif ! has_re "$S3" '^[[:space:]]+shell:[[:space:]]*bash[[:space:]]*$'; then
    bad "TODO 1：defaults.run 里缺少 shell: bash（不写就没有 pipefail，README 第 4 节）"
  elif ! has_re "$S3" '^[[:space:]]+working-directory:[[:space:]]*["'"'"']?day18-cicd-runner-checkout/ex3/?["'"'"']?[[:space:]]*$'; then
    bad "TODO 1：defaults.run 里缺少 working-directory: day18-cicd-runner-checkout/ex3"
  else
    ok "TODO 1：defaults.run 设置了 shell: bash 和 working-directory"
  fi

  check_runs_on "$S3" "TODO 2"
  if check_checkout "$S3" "TODO 3"; then
    co_line="$(first_line "$S3" "actions/checkout@")"
    where_line="$(first_line "$S3" "name: Show where we are")"
    if [[ "$co_line" -lt "$where_line" ]]; then
      ok "TODO 3：checkout 是第一步"
    else
      bad "TODO 3：checkout 要放在第一步（\"Show where we are\" 之前）"
    fi
  fi

  if [[ "$(first_line "$S3" "name: Run site check")" -eq 0 ]]; then
    bad "TODO 4：找不到 name 为 \"Run site check\" 的步骤"
  elif has_re "$S3" 'run:[[:space:]]*\./ci/check-site\.sh[[:space:]]+["'"'"']?site["'"'"']?[[:space:]]*$'; then
    ok "TODO 4：用 ./ci/check-site.sh site 调用脚本"
  elif has_re "$S3" 'run:[[:space:]]*(bash|sh)[[:space:]]+(\./)?ci/check-site\.sh'; then
    bad "TODO 4：要求用 ./ci/check-site.sh site 调用（靠可执行权限 + shebang），不要用 bash ci/... 绕过权限（README 第 5 节）"
  elif has_re "$S3" 'run:.*day18-cicd-runner-checkout/ex3/ci/check-site\.sh'; then
    bad "TODO 4：已经用 defaults 设了 working-directory，路径要相对 ex3 写：./ci/check-site.sh site"
  else
    bad "TODO 4：\"Run site check\" 步骤应是单行 run: ./ci/check-site.sh site"
  fi

  neg_name="Script must fail on missing page"
  neg_line="$(first_line "$S3" "name: $neg_name")"
  if [[ "$neg_line" -eq 0 ]]; then
    bad "TODO 5：找不到 name 为 \"$neg_name\" 的步骤"
  elif ! grep -Eq '^[[:space:]]*run:[[:space:]]*\|[[:space:]]*$' <<< "$(next_code_line "$S3" "$neg_line")"; then
    bad "TODO 5：\"$neg_name\" 的下一行应是 run: |（这是多行命令）"
  else
    extract_block "$S3" "$neg_name" > "$TMP/neg.sh"
    if ! grep -q 'no-such-dir' "$TMP/neg.sh"; then
      bad "TODO 5：要用检查脚本去检查一个不存在的目录 no-such-dir"
    elif ! shellcheck -s bash "$TMP/neg.sh" > "$TMP/negsc.out" 2>&1; then
      bad "TODO 5：这段 run 脚本 shellcheck 有警告："
      sed 's/^/      /' "$TMP/negsc.out"
    else
      # 真实执行：用你的脚本跑一遍，应该成功
      mkdir -p "$TMP/real/ci"
      if [[ -f "$EX3_SH" ]]; then cp "$EX3_SH" "$TMP/real/ci/check-site.sh"; fi
      chmod +x "$TMP/real/ci/check-site.sh" 2>/dev/null || true
      set +e
      (cd "$TMP/real" && bash -eo pipefail "$TMP/neg.sh") > "$TMP/negr.out" 2>&1
      rc_real=$?
      set -e
      # 再换成一个「永远成功」的假脚本跑一遍，这一步必须失败
      mkdir -p "$TMP/fake/ci"
      printf '#!/usr/bin/env bash\nexit 0\n' > "$TMP/fake/ci/check-site.sh"
      chmod +x "$TMP/fake/ci/check-site.sh"
      set +e
      (cd "$TMP/fake" && bash -eo pipefail "$TMP/neg.sh") > "$TMP/negf.out" 2>&1
      rc_fake=$?
      set -e
      if [[ "$rc_real" -ne 0 ]]; then
        bad "TODO 5：配合你的检查脚本执行，这一步本应成功，实际退出码 $rc_real，输出："
        sed 's/^/      /' "$TMP/negr.out"
      elif ! grep -q 'OK: 检查脚本正确地失败了' "$TMP/negr.out"; then
        bad "TODO 5：成功时应打印 \"OK: 检查脚本正确地失败了\""
      elif [[ "$rc_fake" -eq 0 ]]; then
        bad "TODO 5：把检查脚本换成一个永远 exit 0 的假脚本后，这一步居然还是成功——如果脚本成功了，要 echo 错误到 stderr 并 exit 1"
      elif ! grep -q '居然成功了' "$TMP/negf.out"; then
        bad "TODO 5：假脚本场景下退出码对了，但没打印 \"ERROR: 检查脚本面对不存在的目录居然成功了\""
      else
        ok "TODO 5：真实执行验证——真脚本下这一步成功，换成永远成功的假脚本时这一步会失败"
      fi
    fi
  fi
fi
if [[ "$CUR_FAIL" -eq 0 ]]; then echo "  → 练习 3 ✓ 通过"; PASSED=$((PASSED + 1)); else echo "  → 练习 3 ✗ 未通过"; fi
echo

echo "结果：$PASSED/3 通过"
if [[ "$PASSED" -eq 3 ]]; then
  echo "本地检查全过。git add / commit / push 之后，到 GitHub Actions 页面确认 3 个 day18 workflow 都是绿的。"
  exit 0
fi
exit 1
