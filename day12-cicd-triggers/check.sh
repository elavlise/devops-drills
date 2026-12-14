#!/usr/bin/env bash
# Day 12 检查器：CI/CD 第 2 课 · 触发器
# 用法（在 devops-drills 仓库根目录）：bash day12-cicd-triggers/check.sh
# 兼容 macOS 自带的 bash 3.2。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
WF_DIR="${ROOT}/.github/workflows"

EX1="${WF_DIR}/day12-ex1-push-filter.yml"
EX2="${WF_DIR}/day12-ex2-pr-check.yml"
EX3="${WF_DIR}/day12-ex3-manual-deploy.yml"

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/day12-check.XXXXXX")"
cleanup() { rm -rf "${TMP_DIR}"; }
trap cleanup EXIT

# ---------- 工具检查 ----------
missing=0
need() {
  # $1 = 命令名, $2 = 安装命令
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "缺少工具 $1，请先安装：$2"
    missing=1
  fi
}
need actionlint "brew install actionlint"
need shellcheck "brew install shellcheck"
need yq "brew install yq"
if [[ "${missing}" -ne 0 ]]; then
  echo "（actionlint 会自动调用 shellcheck 检查 run 里的脚本，所以三个都要装）"
  exit 2
fi

# ---------- 小工具函数 ----------
ERRORS=""
err() { ERRORS="${ERRORS}    - $1"$'\n'; }

# 取一个标量值；不存在时输出空字符串
yval() { yq -r "$1 // \"\"" "$2" 2>/dev/null || true; }
# 取一个列表，每个元素一行；不存在或不是列表时输出空
ylist() { yq -r "($1 // []) | .[]" "$2" 2>/dev/null || true; }
# 判断 map 里有没有某个 key，输出 true/false
yhas() {
  local out
  out="$(yq -r "$1 | has(\"$2\")" "$3" 2>/dev/null || true)"
  if [[ "${out}" == "true" ]]; then echo true; else echo false; fi
}
# 去掉所有空格，便于比较 ${{ xxx }} 这类表达式
nospace() { printf '%s' "$1" | tr -d ' '; }
# 列表（多行文本）里是否有某一整行
has_line() { printf '%s\n' "$1" | grep -qxF -- "$2"; }
# 某一整行在列表里是第几行（找不到输出 0）
line_no() {
  local n
  n="$(printf '%s\n' "$1" | grep -nxF -- "$2" | head -n 1 | cut -d: -f1 || true)"
  echo "${n:-0}"
}

PASS=0
FAIL=0
report() {
  # $1 = 题目名
  if [[ -z "${ERRORS}" ]]; then
    echo "✓ $1"
    PASS=$((PASS + 1))
  else
    echo "✗ $1"
    printf '%s' "${ERRORS}"
    FAIL=$((FAIL + 1))
  fi
  ERRORS=""
}

# 先跑 actionlint；返回 0 表示文件至少是合法 YAML，可以继续做结构检查
lint() {
  local f="$1" out
  if [[ ! -f "${f}" ]]; then
    err "找不到文件 ${f#"${ROOT}"/}。zip 要在仓库根目录解压，.github 是隐藏目录（ls -a 才看得到）"
    return 1
  fi
  if ! out="$(actionlint -no-color "${f}" 2>&1)"; then
    err "actionlint 报错（先把这些修掉，每行开头是 文件:行:列）："
    while IFS= read -r line; do
      [[ -n "${line}" ]] && err "    ${line#"${ROOT}"/}"
    done <<EOF
${out}
EOF
  fi
  if ! yq -r '.' "${f}" >/dev/null 2>&1; then
    err "YAML 解析失败：检查缩进（只能用空格）和引号——以 * 或 ! 开头的模式必须加单引号"
    return 1
  fi
  return 0
}

# ======================= 练习 1 =======================
if lint "${EX1}"; then
  branches="$(ylist '.on.push.branches' "${EX1}" | paste -sd ' ' -)"
  if [[ -z "${branches}" ]]; then
    branches="$(yval '.on.push.branches' "${EX1}")"
  fi
  if [[ "${branches}" != "main" ]]; then
    err "TODO 1：on.push.branches 应该只包含 main，现在是：${branches:-<没写>}"
  fi

  paths="$(ylist '.on.push.paths' "${EX1}")"
  if ! has_line "${paths}" 'day12-cicd-triggers/site/**'; then
    err "TODO 2：on.push.paths 里缺少 day12-cicd-triggers/site/**（用 ** 才能匹配子目录里的文件）"
  fi
  if ! has_line "${paths}" '.github/workflows/day12-ex1-push-filter.yml'; then
    err "TODO 2：on.push.paths 里缺少 workflow 文件自己 .github/workflows/day12-ex1-push-filter.yml"
  fi
  if [[ "$(yhas '.on.push' 'paths-ignore' "${EX1}")" == "true" ]]; then
    err "TODO 2：本题要求用 paths，不要再写 paths-ignore"
  fi

  if [[ "$(yhas '.on' 'workflow_dispatch' "${EX1}")" != "true" ]]; then
    err "TODO 3：on 下面缺少 workflow_dispatch（要和 push 同一层缩进）"
  fi

  branch_env="$(nospace "$(yval '.jobs.show.steps[0].env.BRANCH' "${EX1}")")"
  if [[ "${branch_env}" != '${{github.ref_name}}' ]]; then
    err "TODO 4：env.BRANCH 应该是 \${{ github.ref_name }}，现在是：${branch_env:-<没写>}"
  fi
fi
report "练习 1 day12-ex1-push-filter.yml"

# ======================= 练习 2 =======================
if lint "${EX2}"; then
  if [[ "$(yhas '.on' 'pull_request' "${EX2}")" != "true" ]]; then
    err "BUG 1：on 下面没有 pull_request 事件（检查拼写：pull_request，单数）"
  else
    if [[ "$(yhas '.on.pull_request' 'types' "${EX2}")" == "true" ]]; then
      types="$(ylist '.on.pull_request.types' "${EX2}")"
      for t in opened synchronize reopened; do
        if ! has_line "${types}" "${t}"; then
          err "BUG 2：types 里缺少 ${t}（或者干脆删掉 types 行，用默认值）"
        fi
      done
    fi

    if [[ "$(yhas '.on.pull_request' 'paths-ignore' "${EX2}")" == "true" ]]; then
      err "BUG 3：paths-ignore 还在，应该删掉，把排除规则写进 paths"
    fi
    paths="$(ylist '.on.pull_request.paths' "${EX2}")"
    pos="$(line_no "${paths}" 'day12-cicd-triggers/**')"
    neg="$(line_no "${paths}" '!day12-cicd-triggers/**/*.md')"
    if [[ "${pos}" -eq 0 ]]; then
      err "BUG 3：paths 里原有的 day12-cicd-triggers/** 不见了，不要删它"
    fi
    if ! has_line "${paths}" '.github/workflows/day12-ex2-pr-check.yml'; then
      err "BUG 3：paths 里原有的 workflow 文件路径不见了，不要删它"
    fi
    if [[ "${neg}" -eq 0 ]]; then
      err "BUG 3：paths 里缺少排除规则 '!day12-cicd-triggers/**/*.md'（记得加单引号）"
    elif [[ "${pos}" -gt "${neg}" ]]; then
      err "BUG 3：! 排除规则写在了 day12-cicd-triggers/** 前面，会被后面的正向模式重新包含进来；把它挪到后面"
    fi
  fi

  runs="$(yq -r '.jobs[].steps[].run // ""' "${EX2}" 2>/dev/null || true)"
  if printf '%s\n' "${runs}" | grep -qF 'github.event.pull_request.title'; then
    err "BUG 4：run 里还直接引用了 github.event.pull_request.title，要改成通过 env 传入"
  fi
  if ! printf '%s\n' "${runs}" | grep -qF 'PR_TITLE'; then
    err "BUG 4：run 里没有用到 \${PR_TITLE}"
  fi
  title_env="$(nospace "$(yval '.jobs["pr-info"].steps[0].env.PR_TITLE' "${EX2}")")"
  if [[ "${title_env}" != '${{github.event.pull_request.title}}' ]]; then
    err "BUG 4：env.PR_TITLE 应该是 \${{ github.event.pull_request.title }}，现在是：${title_env:-<没写>}"
  fi
fi
report "练习 2 day12-ex2-pr-check.yml"

# ======================= 练习 3 =======================
# 在本机用给定的环境变量跑一遍抠出来的脚本；结果放在 RUN_OUT / RUN_CODE
RUN_OUT=""
RUN_CODE=0
run_case() {
  # $1=DEPLOY_ENV $2=VERSION $3=DRY_RUN
  if RUN_OUT="$(DEPLOY_ENV="$1" VERSION="$2" DRY_RUN="$3" bash -e -o pipefail "${TMP_DIR}/ex3.sh" 2>&1)"; then
    RUN_CODE=0
  else
    RUN_CODE=$?
  fi
}

if lint "${EX3}"; then
  if [[ "$(yhas '.on' 'workflow_dispatch' "${EX3}")" != "true" ]]; then
    err "on 下面必须有 workflow_dispatch"
  else
    opts="$(ylist '.on.workflow_dispatch.inputs.target_env.options' "${EX3}" | tr '\n' ' ')"
    if [[ "${opts}" != "dev staging prod " ]]; then
      err "TODO 1：target_env.options 应依次为 dev、staging、prod，现在是：${opts:-<没写>}"
    fi

    if [[ "$(yval '.on.workflow_dispatch.inputs.dry_run.type' "${EX3}")" != "boolean" ]]; then
      err "TODO 2：dry_run 的 type 应该是 boolean"
    fi
    if [[ "$(yval '.on.workflow_dispatch.inputs.dry_run.default' "${EX3}")" != "true" ]]; then
      err "TODO 2：dry_run 的 default 应该是 true（不加引号的布尔值）"
    fi

    if [[ "$(yval '.on.workflow_dispatch.inputs.version.type' "${EX3}")" != "string" ]]; then
      err "TODO 3：version 的 type 应该是 string"
    fi
    if [[ "$(yval '.on.workflow_dispatch.inputs.version.required' "${EX3}")" != "true" ]]; then
      err "TODO 3：version 应该 required: true"
    fi
  fi

  step='.jobs.deploy.steps[0]'
  for pair in 'DEPLOY_ENV:target_env' 'DRY_RUN:dry_run' 'VERSION:version'; do
    var="${pair%%:*}"
    input="${pair##*:}"
    got="$(nospace "$(yval "${step}.env.${var}" "${EX3}")")"
    want="\${{inputs.${input}}}"
    if [[ "${got}" != "${want}" ]]; then
      err "TODO 4：env.${var} 应该是 \${{ inputs.${input} }}，现在是：${got:-<没写>}"
    fi
  done

  yq -r "${step}.run // \"\"" "${EX3}" > "${TMP_DIR}/ex3.sh" 2>/dev/null || true
  if grep -qF '${{' "${TMP_DIR}/ex3.sh"; then
    err "run 里出现了 \${{ }}：输入要先放进 env，run 里只用 \"\${变量}\""
  elif grep -qE '^[[:space:]]*if TODO' "${TMP_DIR}/ex3.sh"; then
    err "TODO 5：if 后面的 TODO 还没换成条件"
  else
    run_case prod 1.2.0 false
    if [[ "${RUN_CODE}" -eq 0 ]]; then
      err "TODO 5：target_env=prod、version=1.2.0（没有 v）时应该报错退出，但脚本成功了。检查条件里的 && 和 != v*（v* 不能加引号）"
    fi
    run_case prod 1.2.0 true
    if [[ "${RUN_CODE}" -eq 0 ]]; then
      err "TODO 5：prod + version=1.2.0 + 演练模式，也应该被安全闸拦下（安全闸要放在 dry_run 判断之前）"
    fi
    run_case prod v1.2.0 false
    if [[ "${RUN_CODE}" -ne 0 ]]; then
      err "TODO 5：prod + v1.2.0 应该放行，但脚本退出码是 ${RUN_CODE}。常见原因：把 v* 写成了 \"v*\"，加了引号就变成和字面量 v* 比较。输出：$(printf '%s' "${RUN_OUT}" | tr '\n' ' ')"
    elif ! printf '%s\n' "${RUN_OUT}" | grep -qF 'DEPLOY v1.2.0 to prod'; then
      err "prod + v1.2.0 + dry_run=false 时输出里应该有「DEPLOY v1.2.0 to prod」"
    fi
    run_case dev 1.2.0 true
    if [[ "${RUN_CODE}" -ne 0 ]]; then
      err "TODO 5：dev 环境不该受安全闸限制（version=1.2.0 也要放行），但脚本退出码是 ${RUN_CODE}"
    elif ! printf '%s\n' "${RUN_OUT}" | grep -qF 'DRY RUN'; then
      err "dev + dry_run=true 时输出里应该有「DRY RUN」"
    fi
  fi
fi
report "练习 3 day12-ex3-manual-deploy.yml"

echo
echo "通过 ${PASS}/3"
if [[ "${FAIL}" -ne 0 ]]; then
  exit 1
fi
echo "全部通过。git add、commit、push 之后，去 GitHub 的 Actions 页按 README 最后一节动手观察。"
