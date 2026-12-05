#!/usr/bin/env bash
# =============================================================================
# Day 06 自动检查：GitHub Actions 第一个 workflow
#
# 用法（在 devops-drills 仓库的任意位置都行）：
#   bash day06-cicd-first-workflow/check.sh            # 本地检查（push 之前跑）
#   bash day06-cicd-first-workflow/check.sh --remote   # push 之后，检查 GitHub 上的真实运行结果
#
# 本地检查做什么：
#   1. actionlint 静态检查 workflow（会顺带用 shellcheck 检查 run: 里的脚本）
#   2. 把 YAML 转成 JSON，逐条核对题目要求
#   3. 把你写的 run: 脚本取出来，放进 ubuntu:24.04 容器里，按 GitHub runner
#      同样的 bash 参数真实执行，比对输出
#
# 调试用：设置 DAY06_NO_DOCKER=1 会改用本机 bash 执行脚本（macOS 上练习 3 的
# runner-report 必然失败，因为 Mac 没有 /etc/os-release），正常使用不要设置。
#
# 兼容 macOS 自带的 bash 3.2。
# =============================================================================
set -euo pipefail

readonly IMAGE="ubuntu:24.04"
readonly FAKE_SHA="3f2a9c1e7b4d5a6f8e9d0c1b2a3f4e5d6c7b8a90"
readonly FAKE_BRANCH="main"
readonly FAKE_ACTOR="octocat"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel 2>/dev/null || true)"
if [[ -z "$REPO_ROOT" ]]; then
  # 不在 git 仓库里时，假设 check.sh 所在目录的上一级就是仓库根目录
  REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
fi
readonly SCRIPT_DIR REPO_ROOT
readonly WF_DIR="$REPO_ROOT/.github/workflows"

if [[ -t 1 ]]; then
  GREEN=$'\033[32m'; RED=$'\033[31m'; YELLOW=$'\033[33m'; RESET=$'\033[0m'
else
  GREEN=""; RED=""; YELLOW=""; RESET=""
fi

usage() {
  sed -n '2,20p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

MODE="local"
case "${1:-}" in
  "") ;;
  --remote) MODE="remote" ;;
  -h|--help) usage; exit 0 ;;
  *) echo "未知参数：$1（用 --help 查看用法）" >&2; exit 2 ;;
esac

# ----------------------------------------------------------------------------
# 工具检查
# ----------------------------------------------------------------------------
MISSING=0
need() {
  # $1 = 命令名, $2 = 安装提示
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "${RED}✗ 缺少工具：$1${RESET}  安装：$2" >&2
    MISSING=1
  fi
}

TMP_DIR=""
cleanup() {
  if [[ -n "$TMP_DIR" && -d "$TMP_DIR" ]]; then
    rm -rf "$TMP_DIR"
  fi
}
trap cleanup EXIT

# ----------------------------------------------------------------------------
# 通用小工具
# ----------------------------------------------------------------------------
REASON=""
J=""   # 当前题目 YAML 转成的 JSON 文件路径

yaml_to_json() {
  # $1 = yaml 文件, $2 = 输出 json 文件
  # 兼容两种 yq：Homebrew 装的是 mikefarah/yq（Go 版）；另一种是 Python 的 kislyuk/yq
  if yq --version 2>&1 | grep -q 'mikefarah'; then
    yq -o=json '.' "$1" > "$2"
  else
    yq '.' "$1" > "$2"
  fi
}

# jq 表达式里用 $j 表示「当前 job id」，$n 表示「当前 step 名字」
jq_true() {
  # $1 = job id（可为空）, $2 = step 名（可为空）, $3 = jq 表达式；表达式为真返回 0
  jq -e --arg j "$1" --arg n "$2" "$3" "$J" >/dev/null 2>&1
}

jq_get() {
  jq -r --arg j "$1" --arg n "$2" "$3" "$J"
}

expect() {
  # $1 = job, $2 = step, $3 = jq 表达式, $4 = 失败原因
  if jq_true "$1" "$2" "$3"; then
    return 0
  fi
  REASON="$4"
  return 1
}

# on: 在 YAML 1.1 解析器里会被当成布尔值 true，所以两个键都要看
readonly ON_HAS_PUSH='(if has("on") then .on else .["true"] end) as $on
  | ($on == "push")
    or (($on | type) == "array" and ($on | any(.[]; . == "push")))
    or (($on | type) == "object" and ($on | has("push")))'

lint_and_load() {
  # $1 = workflow 文件；actionlint 通过并成功转成 JSON 返回 0
  local f="$1" out
  if [[ ! -f "$f" ]]; then
    REASON="找不到文件 $f —— zip 是不是没有解压到仓库根目录？"
    return 1
  fi
  if ! out="$(actionlint -no-color "$f" 2>&1)"; then
    REASON="actionlint 报错（先把这些修掉）：
$(printf '%s\n' "$out" | sed 's/^/      /')"
    return 1
  fi
  J="$TMP_DIR/$(basename "$f").json"
  if ! yaml_to_json "$f" "$J" 2>/dev/null; then
    REASON="YAML 解析失败，检查缩进（只能用空格，不能用 Tab）"
    return 1
  fi
  return 0
}

check_job_basics() {
  # $1 = job id
  expect "$1" "" '.jobs[$j] != null' "缺少 job：$1" || return 1
  expect "$1" "" '.jobs[$j]["runs-on"] == "ubuntu-24.04"' \
    "job $1 的 runs-on 必须是 ubuntu-24.04（不要用 ubuntu-latest）" || return 1
  expect "$1" "" '(.jobs[$j]["timeout-minutes"] | type) == "number"
                  and (.jobs[$j]["timeout-minutes"] | . == floor and . >= 1 and . <= 10)' \
    "job $1 必须设置 timeout-minutes，取 1 到 10 的整数" || return 1
  return 0
}

check_step_exists() {
  # $1 = job, $2 = step 名
  expect "$1" "$2" '[.jobs[$j].steps[]? | select(.name == $n)] | length == 1' \
    "job $1 里必须有且只有一个名为 \"$2\" 的 step" || return 1
  expect "$1" "$2" '[.jobs[$j].steps[]? | select(.name == $n) | .run] | .[0] | type == "string"' \
    "step \"$2\" 必须用 run: 写命令" || return 1
  expect "$1" "$2" '[.jobs[$j].steps[]? | select(.name == $n) | .run] | .[0] | contains("${{ github.") | not' \
    "step \"$2\" 的 run 里不准出现 \${{ github.xxx }}，改用环境变量（README「脚本注入」）" || return 1
  return 0
}

run_step() {
  # 把某个 step 的 run 脚本取出来，按 GitHub runner 的方式真实执行
  # $1 = job, $2 = step 名, $3 = 挂载为工作目录 /repo 的目录, $4 = 输出目录
  # stdout -> $4/stdout，stderr -> $4/stderr，summary -> $4/summary.md
  # 返回脚本的退出码
  local job="$1" step="$2" repo="$3" out="$4" shell_name rc
  local -a bash_args

  mkdir -p "$out"
  : > "$out/summary.md"
  jq_get "$job" "$step" '[.jobs[$j].steps[]? | select(.name == $n) | .run] | .[0]' > "$out/step.sh"

  # 有效 shell：step 级 > job 级 defaults > workflow 级 defaults
  shell_name="$(jq_get "$job" "$step" '
    ([.jobs[$j].steps[]? | select(.name == $n) | .shell] | .[0])
    // .jobs[$j].defaults.run.shell
    // .defaults.run.shell
    // ""')"
  # GitHub 的规则：没写 shell 时是 `bash -e {0}`；写了 shell: bash 是
  # `bash --noprofile --norc -eo pipefail {0}`
  if [[ "$shell_name" == "bash" ]]; then
    bash_args=(--noprofile --norc -eo pipefail)
  else
    bash_args=(-e)
  fi

  rc=0
  if [[ "${DAY06_NO_DOCKER:-}" == "1" ]]; then
    (
      cd "$repo"
      CI=true GITHUB_ACTIONS=true \
      GITHUB_SHA="$FAKE_SHA" GITHUB_REF_NAME="$FAKE_BRANCH" GITHUB_ACTOR="$FAKE_ACTOR" \
      GITHUB_STEP_SUMMARY="$out/summary.md" \
        bash "${bash_args[@]}" "$out/step.sh"
    ) > "$out/stdout" 2> "$out/stderr" || rc=$?
  else
    docker run --rm --network none \
      --user "$(id -u):$(id -g)" \
      -v "$repo":/repo:ro -v "$out":/out -w /repo \
      -e CI=true -e GITHUB_ACTIONS=true \
      -e GITHUB_SHA="$FAKE_SHA" -e GITHUB_REF_NAME="$FAKE_BRANCH" -e GITHUB_ACTOR="$FAKE_ACTOR" \
      -e GITHUB_STEP_SUMMARY=/out/summary.md \
      "$IMAGE" bash "${bash_args[@]}" /out/step.sh \
      > "$out/stdout" 2> "$out/stderr" || rc=$?
  fi
  return "$rc"
}

show_file() {
  # 把文件内容缩进后返回，用于拼接失败原因
  if [[ -s "$1" ]]; then
    sed 's/^/        /' "$1"
  else
    echo "        （空）"
  fi
}

# ----------------------------------------------------------------------------
# 练习 1
# ----------------------------------------------------------------------------
check_ex1() {
  local f="$WF_DIR/day06-01-hello.yml" out expected
  lint_and_load "$f" || return 1
  expect "" "" '.name == "day06 hello"' '顶层 name 必须是 "day06 hello"' || return 1
  expect "" "" "$ON_HAS_PUSH" '触发条件必须是 push' || return 1
  expect "" "" '.jobs | keys == ["hello"]' 'jobs 下必须只有一个 job：hello' || return 1
  check_job_basics hello || return 1
  check_step_exists hello "Say hello" || return 1

  out="$TMP_DIR/ex1"
  mkdir -p "$out/repo"
  if ! run_step hello "Say hello" "$out/repo" "$out/run"; then
    REASON="\"Say hello\" 在 ubuntu:24.04 里执行失败，stderr：
$(show_file "$out/run/stderr")"
    return 1
  fi
  expected="Hello, DevOps"
  if [[ "$(cat "$out/run/stdout")" != "$expected" ]]; then
    REASON="\"Say hello\" 的输出必须恰好是一行：$expected
      你的输出：
$(show_file "$out/run/stdout")"
    return 1
  fi
  return 0
}

# ----------------------------------------------------------------------------
# 练习 2
# ----------------------------------------------------------------------------
check_ex2() {
  local f="$WF_DIR/day06-02-info.yml" out expected
  lint_and_load "$f" || return 1
  expect "" "" '.name == "day06 info"' '顶层 name 必须是 "day06 info"' || return 1
  expect "" "" "$ON_HAS_PUSH" '触发条件必须是 push' || return 1
  expect "" "" '.jobs | keys == ["info"]' 'jobs 下必须只有一个 job：info' || return 1
  check_job_basics info || return 1
  check_step_exists info "Show context" || return 1
  check_step_exists info "Write summary" || return 1
  expect info "Write summary" '[.jobs[$j].steps[]? | select(.name == $n) | .shell] | .[0] == "bash"' \
    '"Write summary" 这个 step 上必须写 shell: bash' || return 1
  expect info "Write summary" '[.jobs[$j].steps[]? | select(.name == $n) | .run] | .[0] | contains("GITHUB_STEP_SUMMARY")' \
    '"Write summary" 必须写入 $GITHUB_STEP_SUMMARY' || return 1

  out="$TMP_DIR/ex2"
  mkdir -p "$out/repo"

  if ! run_step info "Show context" "$out/repo" "$out/ctx"; then
    REASON="\"Show context\" 执行失败，stderr：
$(show_file "$out/ctx/stderr")"
    return 1
  fi
  expected="sha=$FAKE_SHA
branch=$FAKE_BRANCH
actor=$FAKE_ACTOR"
  if [[ "$(cat "$out/ctx/stdout")" != "$expected" ]]; then
    REASON="\"Show context\" 输出不对。用测试值 GITHUB_SHA=$FAKE_SHA GITHUB_REF_NAME=$FAKE_BRANCH GITHUB_ACTOR=$FAKE_ACTOR 执行时，应该恰好输出：
$(printf '%s\n' "$expected" | sed 's/^/        /')
      你的输出：
$(show_file "$out/ctx/stdout")"
    return 1
  fi

  if ! run_step info "Write summary" "$out/repo" "$out/sum"; then
    REASON="\"Write summary\" 执行失败，stderr：
$(show_file "$out/sum/stderr")"
    return 1
  fi
  local line
  for line in "## day06 info" "- sha: $FAKE_SHA" "- branch: $FAKE_BRANCH"; do
    if ! grep -qxF -- "$line" "$out/sum/summary.md"; then
      REASON="\$GITHUB_STEP_SUMMARY 里缺少这一行（必须一字不差）：$line
      当前 summary 内容：
$(show_file "$out/sum/summary.md")"
      return 1
    fi
  done
  return 0
}

# ----------------------------------------------------------------------------
# 练习 3
# ----------------------------------------------------------------------------
make_fixtures() {
  # $1 = 根目录；造两套假仓库：good（全部合法）和 bad（有两个坏文件）
  local root="$1"
  mkdir -p "$root/good/sub dir" "$root/good/.git/hooks"
  printf '#!/usr/bin/env bash\necho ok\n' > "$root/good/ok.sh"
  printf '#!/usr/bin/env bash\nif true; then echo ok; fi\n' > "$root/good/sub dir/ok 2.sh"
  # .git 里的坏文件必须被排除，否则 good 仓库会误报
  printf 'if then fi\n' > "$root/good/.git/hooks/broken.sh"

  mkdir -p "$root/bad/sub dir"
  printf '#!/usr/bin/env bash\necho a\n' > "$root/bad/a.sh"
  printf '#!/usr/bin/env bash\nif then fi\n' > "$root/bad/sub dir/broken file.sh"
  printf '#!/usr/bin/env bash\necho z\n' > "$root/bad/z.sh"
  printf '#!/usr/bin/env bash\nfor x in; do\n' > "$root/bad/zz-broken.sh"
}

check_ex3() {
  local f="$WF_DIR/day06-03-smoke.yml" out
  lint_and_load "$f" || return 1
  expect "" "" '.name == "day06 smoke"' '顶层 name 必须是 "day06 smoke"' || return 1
  expect "" "" "$ON_HAS_PUSH" '触发条件必须是 push' || return 1
  expect "" "" '.permissions == {"contents": "read"}' \
    '顶层 permissions 必须只有 contents: read' || return 1
  expect "" "" '.defaults.run.shell == "bash"' \
    '顶层 defaults.run.shell 必须是 bash' || return 1
  expect "" "" '(.jobs | keys) == ["repo-check", "runner-report"]' \
    'jobs 下必须正好是 repo-check 和 runner-report 两个 job' || return 1
  check_job_basics repo-check || return 1
  check_job_basics runner-report || return 1
  expect "" "" '(.jobs["repo-check"] | has("needs") | not) and (.jobs["runner-report"] | has("needs") | not)' \
    '两个 job 要并行，不要写 needs' || return 1
  expect "repo-check" "" '(.jobs[$j].steps[0].uses // "") | startswith("actions/checkout@")' \
    'repo-check 的第 1 个 step 必须是 uses: actions/checkout@v6' || return 1
  check_step_exists repo-check "Syntax check shell scripts" || return 1
  check_step_exists runner-report "Runner report" || return 1

  out="$TMP_DIR/ex3"
  make_fixtures "$out/fixtures"

  # 3a：全部合法的仓库 -> 必须退出 0
  if ! run_step repo-check "Syntax check shell scripts" "$out/fixtures/good" "$out/good"; then
    REASON="仓库里所有 .sh 都合法（含带空格的文件名；.git 里的坏文件应被排除）时，step 却失败了。stdout/stderr：
$(show_file "$out/good/stdout")
$(show_file "$out/good/stderr")"
    return 1
  fi

  # 3b：有两个坏文件的仓库 -> 必须非 0 退出，并且两个坏文件都要被报出来
  if run_step repo-check "Syntax check shell scripts" "$out/fixtures/bad" "$out/bad"; then
    REASON="仓库里有语法错误的 .sh，step 却退出 0 —— 坏文件没被发现（常见原因：find -exec ... \\; 吞掉了退出码）"
    return 1
  fi
  local name
  for name in "broken file.sh" "zz-broken.sh"; do
    if ! cat "$out/bad/stdout" "$out/bad/stderr" | grep -qF -- "$name"; then
      REASON="有两个坏文件，但输出里没看到 \"$name\" —— 必须检查完所有文件、每个坏文件都报出来，不能遇到第一个就停。你的输出：
$(show_file "$out/bad/stdout")
$(show_file "$out/bad/stderr")"
      return 1
    fi
  done

  # 3c：runner report
  mkdir -p "$out/empty"
  if ! run_step runner-report "Runner report" "$out/empty" "$out/report"; then
    REASON="\"Runner report\" 执行失败，stderr：
$(show_file "$out/report/stderr")"
    return 1
  fi
  if ! grep -qxF -- "## Runner report" "$out/report/summary.md"; then
    REASON="summary 里缺少单独一行：## Runner report。当前内容：
$(show_file "$out/report/summary.md")"
    return 1
  fi
  if ! grep -qF -- "Ubuntu 24.04" "$out/report/summary.md"; then
    REASON="summary 里没有操作系统名称（PRETTY_NAME，应包含 Ubuntu 24.04）。当前内容：
$(show_file "$out/report/summary.md")"
    return 1
  fi
  if ! grep -qF -- "Linux" "$out/report/summary.md"; then
    REASON="summary 里没有内核信息（uname -sr 的输出以 Linux 开头）。当前内容：
$(show_file "$out/report/summary.md")"
    return 1
  fi
  return 0
}

# ----------------------------------------------------------------------------
# --remote：检查 GitHub 上的真实运行结果
# ----------------------------------------------------------------------------
check_remote() {
  need gh "brew install gh，然后 gh auth login"
  need git "xcode-select --install"
  if [[ "$MISSING" -ne 0 ]]; then exit 1; fi
  if ! gh auth status >/dev/null 2>&1; then
    echo "${RED}✗ gh 还没登录，先运行：gh auth login${RESET}" >&2
    exit 1
  fi

  local head_sha wf line status conclusion run_sha url failed=0
  head_sha="$(git -C "$REPO_ROOT" rev-parse HEAD)"
  echo "当前本地 HEAD：$head_sha"
  echo
  for wf in day06-01-hello.yml day06-02-info.yml day06-03-smoke.yml; do
    if ! line="$(cd "$REPO_ROOT" && gh run list --workflow "$wf" --limit 1 \
        --json status,conclusion,headSha,url \
        --jq 'if length == 0 then "none" else (.[0] | "\(.status)|\(.conclusion)|\(.headSha)|\(.url)") end' 2>&1)"; then
      echo "${RED}✗ $wf${RESET}"
      echo "    gh 查询失败（workflow 文件 push 上去了吗？）：$line"
      failed=1
      continue
    fi
    if [[ "$line" == "none" ]]; then
      echo "${RED}✗ $wf${RESET}"
      echo "    GitHub 上还没有这个 workflow 的运行记录 —— 先 git push"
      failed=1
      continue
    fi
    IFS='|' read -r status conclusion run_sha url <<< "$line"
    if [[ "$run_sha" != "$head_sha" ]]; then
      echo "${YELLOW}✗ $wf${RESET}"
      echo "    最近一次运行对应的 commit 是 ${run_sha:0:7}，不是你本地的 HEAD ${head_sha:0:7} —— 还没 push 最新提交？"
      failed=1
    elif [[ "$status" != "completed" ]]; then
      echo "${YELLOW}… $wf${RESET}"
      echo "    还在运行（状态：$status），等一会儿再跑，或者 gh run watch"
      failed=1
    elif [[ "$conclusion" != "success" ]]; then
      echo "${RED}✗ $wf${RESET}"
      echo "    运行结果：$conclusion —— 打开看日志：$url"
      failed=1
    else
      echo "${GREEN}✓ $wf${RESET}  $url"
    fi
  done
  echo
  if [[ "$failed" -ne 0 ]]; then
    echo "${RED}GitHub 上还有没通过的运行。${RESET}"
    exit 1
  fi
  echo "${GREEN}GitHub 上 3 个 workflow 全部运行成功。Day 06 完成。${RESET}"
}

# ----------------------------------------------------------------------------
# 主流程
# ----------------------------------------------------------------------------
if [[ "$MODE" == "remote" ]]; then
  check_remote
  exit 0
fi

need actionlint "brew install actionlint"
need shellcheck "brew install shellcheck（actionlint 用它检查 run: 里的脚本）"
need yq "brew install yq"
need jq "brew install jq"
if [[ "${DAY06_NO_DOCKER:-}" != "1" ]]; then
  need docker "brew install --cask docker，然后打开 Docker Desktop"
fi
if [[ "$MISSING" -ne 0 ]]; then
  exit 1
fi

if [[ "${DAY06_NO_DOCKER:-}" != "1" ]]; then
  if ! docker info >/dev/null 2>&1; then
    echo "${RED}✗ Docker 没在运行：先打开 Docker Desktop，等它显示 running 再跑本脚本${RESET}" >&2
    exit 1
  fi
  if ! docker image inspect "$IMAGE" >/dev/null 2>&1; then
    echo "首次运行：拉取 $IMAGE 镜像……"
    docker pull "$IMAGE" >/dev/null
  fi
fi

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/day06-check.XXXXXX")"

echo "Day 06 · CI/CD 第 1/15 课 · 自动检查"
echo "仓库根目录：$REPO_ROOT"
echo

PASSED=0
TOTAL=3
for i in 1 2 3; do
  REASON=""
  if "check_ex$i"; then
    echo "${GREEN}✓ 练习 $i${RESET}"
    PASSED=$((PASSED + 1))
  else
    echo "${RED}✗ 练习 $i${RESET}"
    echo "    原因：$REASON"
  fi
done

echo
if [[ "$PASSED" -eq "$TOTAL" ]]; then
  echo "${GREEN}本地检查 $PASSED/$TOTAL 全部通过。${RESET}"
  echo "下一步：git add / commit / push，然后运行 bash ${SCRIPT_DIR#"$REPO_ROOT"/}/check.sh --remote 确认 GitHub 上真的跑成功了。"
  exit 0
fi
echo "${RED}本地检查 $PASSED/$TOTAL 通过，继续改。${RESET}"
exit 1
