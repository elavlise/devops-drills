#!/usr/bin/env bash
# Day 24 检查器：CI/CD 第 4 课 · 环境变量、secrets、GITHUB_TOKEN 最小权限
# 用法（在仓库根目录）：bash day24-cicd-env-secrets/check.sh
# 兼容 macOS 自带 bash 3.2。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
WF_DIR="$ROOT/.github/workflows"
EX1="$WF_DIR/day24-ex1-env.yml"
EX2="$WF_DIR/day24-ex2-permissions.yml"
EX3="$WF_DIR/day24-ex3-build-info.yml"

# ---------- 工具检查 ----------
missing=0
for tool in actionlint shellcheck; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "缺少工具：$tool    安装：brew install $tool"
    missing=1
  fi
done
if [[ "$missing" -ne 0 ]]; then
  echo "（actionlint 需要 shellcheck 在 PATH 里，才会检查 run: 里的脚本。两个都要装。）"
  exit 2
fi

for f in "$EX1" "$EX2" "$EX3"; do
  if [[ ! -f "$f" ]]; then
    echo "找不到 $f"
    echo "请确认 zip 是在仓库根目录解压的，并且 .github/workflows/ 下有 day24-ex*.yml。"
    exit 2
  fi
done

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# ---------- 辅助函数 ----------
ex_fail=0
total_fail=0

bad() {
  printf '  ✗ %s\n' "$1"
  ex_fail=1
}

begin_ex() {
  ex_fail=0
  echo
  echo "== 练习 $1：$2 =="
}

end_ex() {
  if [[ "$ex_fail" -eq 0 ]]; then
    echo "✓ 练习 $1 通过"
  else
    echo "✗ 练习 $1 未通过（按上面的 ✗ 逐条改）"
    total_fail=$((total_fail + 1))
  fi
}

# 去掉整行注释后的内容（TODO 注释里提到的关键字不算数）
code_of() {
  grep -vE '^[[:space:]]*#' "$1" || true
}

# 判断一段文本里有没有匹配正则的行（用 here-string，避免 pipefail + grep -q 的竞态）
has() {
  grep -qE -- "$2" <<< "$1"
}

# 在代码里找某个正则，找不到就报错
need() {
  local file="$1" regex="$2" msg="$3"
  if ! has "$(code_of "$file")" "$regex"; then
    bad "$msg"
  fi
}

# 某一行（正则 $2）的下一行是否匹配正则 $3
next_line_is() {
  local file="$1" first="$2" second="$3" pair
  pair="$(grep -A1 -E -- "$first" <<< "$(code_of "$file")" || true)"
  has "$pair" "$second"
}

# 跑 actionlint（内含 shellcheck），失败时把输出缩进打印出来
lint() {
  local file="$1" out
  if out="$(actionlint "$file" 2>&1)"; then
    return 0
  fi
  bad "actionlint 报错（含 shellcheck 对 run: 脚本的检查），原文如下："
  printf '%s\n' "$out" | sed 's/^/      /'
}

# 规则：${{ }} 只许出现在「变量名: ${{ ... }}」这种 env 映射行里，不许出现在 run 脚本里
inline_rule() {
  local file="$1" bad_lines
  # shellcheck disable=SC2016  # '${{' 是要搜索的字面量
  bad_lines="$(code_of "$file" | grep -F '${{' \
    | grep -vE '^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*:[[:space:]]*\$\{\{.*\}\}[[:space:]]*$' || true)"
  bad_lines="$bad_lines$(code_of "$file" | grep -E '^[[:space:]]*(-[[:space:]]*)?run:[[:space:]]*.*\$\{\{' || true)"
  if [[ -n "$bad_lines" ]]; then
    bad "run 脚本里出现了 \${{ }}。先把值放进 env:（变量名: \${{ ... }}），脚本里用 \"\$变量名\"。问题行："
    printf '%s\n' "$bad_lines" | sed 's/^/      /'
  fi
}

# 规则：workflow 顶层 permissions 必须是 contents: read，且全文件不许出现写权限
perm_rule() {
  local file="$1"
  if has "$(code_of "$file")" 'write-all|:[[:space:]]*write[[:space:]]*$'; then
    bad "出现了写权限（write-all 或 xxx: write）。这个 workflow 只需要读代码。"
  fi
  if ! next_line_is "$file" '^permissions:[[:space:]]*$' '^  contents:[[:space:]]*read[[:space:]]*$'; then
    bad "顶层没有写成两行的「permissions:」+「  contents: read」（2 个空格缩进）。"
  fi
}

# 按 step 名字取出它的 run: | 脚本块（去掉公共缩进），写到 $3
extract_run() {
  local file="$1" name="$2" out="$3"
  awk -v name="$name" '
    function ind(s) { match(s, /^ */); return RLENGTH }
    state == 0 {
      p = index($0, "- name: " name)
      if (p > 0 && substr($0, p + 8) == name) state = 1
      next
    }
    state == 1 {
      if ($0 ~ /^ *- /) exit
      if ($0 ~ /^ *run: *\|/) { runind = ind($0); state = 2 }
      next
    }
    state == 2 {
      if ($0 ~ /^ *$/) { print ""; next }
      if (ind($0) <= runind) exit
      if (base == "") base = ind($0)
      print substr($0, base + 1)
    }
  ' "$file" > "$out"
}

# 用和 GitHub 一样的 shell 参数执行脚本：bash --noprofile --norc -eo pipefail
# 用法：run_step 脚本 工作目录 [VAR=值 ...]；stdout+stderr 写到 $TMP/out
run_step() {
  local script="$1" dir="$2"
  shift 2
  (cd "$dir" && env "$@" bash --noprofile --norc -eo pipefail "$script") > "$TMP/out" 2>&1
}

# ================= 练习 1 =================
begin_ex 1 "三层 env + 默认变量 + GITHUB_ENV"
lint "$EX1"
inline_rule "$EX1"
if ! next_line_is "$EX1" '^env:[[:space:]]*$' '^  APP_NAME:[[:space:]]*"?drills-app"?[[:space:]]*$'; then
  bad "TODO 1：顶层 env: 下一行应是「  APP_NAME: drills-app」（2 个空格缩进）。"
fi
if ! next_line_is "$EX1" '^    env:[[:space:]]*$' '^      STAGE:[[:space:]]*"?dev"?[[:space:]]*$'; then
  bad "TODO 2：job 的 env: 下一行应是「      STAGE: dev」（6 个空格缩进）。"
fi
if ! next_line_is "$EX1" '^        env:[[:space:]]*$' '^          GREETING:[[:space:]]*"?hello"?[[:space:]]*$'; then
  bad "TODO 3：step 的 env: 下一行应是「          GREETING: hello」（10 个空格缩进）。"
fi

s="$TMP/ex1_default.sh"
extract_run "$EX1" "读取 GitHub 自带的默认变量" "$s"
if run_step "$s" "$TMP" GITHUB_REPOSITORY=elav/devops-drills GITHUB_SHA=0123456789abcdef0123456789abcdef01234567; then
  grep -qF 'elav/devops-drills' "$TMP/out" || bad "TODO 4：实际运行后没打印出仓库全名。应使用默认变量 \"\$GITHUB_REPOSITORY\"。"
  grep -qF '0123456789abcdef0123456789abcdef01234567' "$TMP/out" || bad "TODO 4：实际运行后没打印出完整 SHA。应使用默认变量 \"\$GITHUB_SHA\"。"
else
  bad "TODO 4：脚本实际运行失败，输出：$(cat "$TMP/out")"
fi

s="$TMP/ex1_write.sh"
extract_run "$EX1" "写入 GITHUB_ENV，传给后面的 step" "$s"
: > "$TMP/github_env"
if run_step "$s" "$TMP" GITHUB_ENV="$TMP/github_env" GITHUB_RUN_NUMBER=42; then
  if ! grep -qx 'BUILD_ID=build-42' "$TMP/github_env"; then
    bad "TODO 5：模拟运行（运行编号=42）后，GITHUB_ENV 文件里没有一行 BUILD_ID=build-42。检查格式「名字=值」，以及是否用 >> 追加到 \"\$GITHUB_ENV\"。"
  fi
else
  bad "TODO 5：脚本实际运行失败，输出：$(cat "$TMP/out")"
fi
need "$EX1" '>>[[:space:]]*"\$\{?GITHUB_ENV\}?"' "TODO 5：要用 >> \"\$GITHUB_ENV\" 追加（带双引号；用 > 会把别人写的变量冲掉）。"

s="$TMP/ex1_read.sh"
extract_run "$EX1" "读取上一步写入的变量" "$s"
if run_step "$s" "$TMP" BUILD_ID=build-42; then
  grep -qF 'build id is build-42' "$TMP/out" || bad "TODO 6：模拟运行后输出里没有「build id is build-42」。用 \"\$BUILD_ID\" 读取。"
else
  bad "TODO 6：脚本实际运行失败，输出：$(cat "$TMP/out")"
fi
end_ex 1

# ================= 练习 2 =================
begin_ex 2 "改错：权限、secrets、注入"
lint "$EX2"
perm_rule "$EX2"
if has "$(code_of "$EX2")" '(^|[^A-Za-z_])secret\.'; then
  bad "错误 2：还有 secret.XXX 的写法。上下文名是 secrets（复数）。"
fi
inline_rule "$EX2"
n="$(code_of "$EX2" | grep -cE '^[[:space:]]+DEMO_TOKEN:[[:space:]]*\$\{\{[[:space:]]*secrets\.DEMO_TOKEN[[:space:]]*\}\}' || true)"
if [[ "$n" -lt 2 ]]; then
  bad "错误 3：「模拟调用 API」这个 step 也要有自己的 env:，写「DEMO_TOKEN: \${{ secrets.DEMO_TOKEN }}」（两个 step 各一份，现在只找到 $n 份）。"
fi
need "$EX2" '^[[:space:]]+COMMIT_MSG:[[:space:]]*\$\{\{[[:space:]]*github\.event\.head_commit\.message[[:space:]]*\}\}' \
  "错误 4：「打印提交信息」这个 step 要加 env:，写「COMMIT_MSG: \${{ github.event.head_commit.message }}」。"

s="$TMP/ex2_api.sh"
extract_run "$EX2" "模拟调用 API" "$s"
if run_step "$s" "$TMP" DEMO_TOKEN=abc123; then
  grep -qF '长度 6' "$TMP/out" || bad "错误 3：模拟 DEMO_TOKEN=abc123 运行后，没打印「长度 6」。脚本里要读 \"\$DEMO_TOKEN\"。"
else
  bad "错误 3：脚本实际运行失败，输出：$(cat "$TMP/out")"
fi

s="$TMP/ex2_msg.sh"
extract_run "$EX2" "打印提交信息" "$s"
# shellcheck disable=SC2016  # 故意传字面量 $(...)，验证它不会被执行
if run_step "$s" "$TMP" 'COMMIT_MSG=fix: $(echo HACKED)'; then
  if grep -qF 'HACKED' "$TMP/out" && ! grep -qF '$(echo HACKED)' "$TMP/out"; then
    bad "错误 4：提交信息里的 \$(...) 被当成命令执行了！说明还在直接拼接。"
  elif ! grep -qF 'fix: $(echo HACKED)' "$TMP/out"; then
    bad "错误 4：模拟提交信息运行后，没原样打印出来。脚本里应 echo \"本次提交：\$COMMIT_MSG\"。"
  fi
else
  bad "错误 4：脚本实际运行失败，输出：$(cat "$TMP/out")"
fi
end_ex 2

# ================= 练习 3 =================
begin_ex 3 "最小权限的构建信息流水线"
lint "$EX3"
perm_rule "$EX3"
inline_rule "$EX3"

s="$TMP/ex3_calc.sh"
extract_run "$EX3" "计算构建信息" "$s"
: > "$TMP/github_env3"
if run_step "$s" "$TMP" GITHUB_ENV="$TMP/github_env3" GITHUB_SHA=0123456789abcdef0123456789abcdef01234567; then
  grep -qx 'SHORT_SHA=0123456' "$TMP/github_env3" \
    || bad "TODO 2：模拟运行后 GITHUB_ENV 里没有「SHORT_SHA=0123456」。写入 SHORT_SHA=\$short_sha。"
  grep -qE '^BUILD_TIME=[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$' "$TMP/github_env3" \
    || bad "TODO 2：模拟运行后 GITHUB_ENV 里没有形如「BUILD_TIME=2027-01-02T00:00:00Z」的一行。写入 BUILD_TIME=\$build_time。"
else
  bad "TODO 2：脚本实际运行失败，输出：$(cat "$TMP/out")"
fi
need "$EX3" '>>[[:space:]]*"\$\{?GITHUB_ENV\}?"' "TODO 2：要用 >> \"\$GITHUB_ENV\" 追加（带双引号）。"

s="$TMP/ex3_info.sh"
extract_run "$EX3" "生成 build-info.txt" "$s"
mkdir -p "$TMP/ws"
if run_step "$s" "$TMP/ws" GITHUB_REPOSITORY=elav/devops-drills SHORT_SHA=0123456 BUILD_TIME=2027-01-02T00:00:00Z; then
  printf 'repo=elav/devops-drills\nsha=0123456\ntime=2027-01-02T00:00:00Z\n' > "$TMP/expected"
  if [[ ! -f "$TMP/ws/build-info.txt" ]]; then
    bad "TODO 3：模拟运行后没有生成 build-info.txt（注意文件名拼写）。"
  elif ! diff -q "$TMP/expected" "$TMP/ws/build-info.txt" >/dev/null; then
    bad "TODO 3：build-info.txt 内容不对。期望（左）vs 实际（右）："
    diff "$TMP/expected" "$TMP/ws/build-info.txt" | sed 's/^/      /' || true
  fi
  grep -qF 'repo=elav/devops-drills' "$TMP/out" || bad "TODO 4：日志里没看到 build-info.txt 的内容。用 cat 打印它。"
else
  bad "TODO 3/4：脚本实际运行失败，输出：$(cat "$TMP/out")"
fi
need "$EX3" '^[[:space:]]*\}[[:space:]]*>[[:space:]]*"?build-info\.txt"?' "TODO 3：要求用 { ...; } > build-info.txt 一次性写入，没找到「} > build-info.txt」这一行。"

need "$EX3" '^[[:space:]]+GH_TOKEN:[[:space:]]*\$\{\{[[:space:]]*(secrets\.GITHUB_TOKEN|github\.token)[[:space:]]*\}\}' \
  "TODO 5：step 的 env: 里要有「GH_TOKEN: \${{ secrets.GITHUB_TOKEN }}」。"
need "$EX3" 'gh api "?repos/\$\{?GITHUB_REPOSITORY\}?"?' "TODO 6：要用 gh api \"repos/\$GITHUB_REPOSITORY\" 查询，仓库名别写死。"
need "$EX3" "(--jq|-q)[[:space:]]+['\"]?\.default_branch['\"]?" "TODO 6：只输出 default_branch 字段：加 --jq '.default_branch'。"
end_ex 3

echo
if [[ "$total_fail" -eq 0 ]]; then
  echo "全部通过。git add / commit / push 之后，去 GitHub 的 Actions 页面确认 3 个 workflow 都是绿的。"
  exit 0
fi
echo "还有 $total_fail 道题没过。"
exit 1
