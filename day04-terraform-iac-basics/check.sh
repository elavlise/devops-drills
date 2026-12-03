#!/usr/bin/env bash
# =====================================================================
# Day 04 · Terraform 第 1 课 自动检查
# 用法：
#   ./check.sh        检查全部 3 题
#   ./check.sh 2      只检查第 2 题
# 原理：把你的 .tf 文件复制到临时目录里真实执行
#   fmt -check → init → validate → plan → apply → 核对文件 → 再 plan → destroy
# 不会在你的练习目录里留下 state 或 .terraform/。
# 兼容 macOS 自带的 bash 3.2。
# =====================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
readonly MARKER="I AM NOT DONE"

WORK_ROOT=""
PASS=0
FAIL=0

cleanup() {
  if [[ -n "$WORK_ROOT" && -d "$WORK_ROOT" ]]; then
    rm -rf "$WORK_ROOT"
  fi
}
trap cleanup EXIT

ok()   { printf '  \033[32m✓\033[0m %s\n' "$1"; }
bad()  { printf '  \033[31m✗\033[0m %s\n' "$1"; }
info() { printf '    %s\n' "$1"; }

# 打印日志最后 N 行，帮助定位失败原因
show_log() {
  local log="$1" n="${2:-25}"
  if [[ -s "$log" ]]; then
    info "---- Terraform 输出（最后 ${n} 行）----"
    tail -n "$n" "$log" | sed 's/^/    | /'
  fi
}

die() {
  printf '\033[31m错误：\033[0m%s\n' "$1" >&2
  exit 2
}

# ---------- 环境检查 ----------
require_tools() {
  if ! command -v terraform >/dev/null 2>&1; then
    die "没找到 terraform。请用 HashiCorp 官方 tap 安装（homebrew-core 里的版本停在 1.5.7，太旧）：
  brew tap hashicorp/tap
  brew install hashicorp/tap/terraform"
  fi
  if ! command -v git >/dev/null 2>&1; then
    die "没找到 git。安装：xcode-select --install  或  brew install git"
  fi

  # 版本必须 >= 1.6.0
  local ver major minor
  ver="$(terraform version | head -n 1 | sed -E 's/^Terraform v([0-9]+\.[0-9]+\.[0-9]+).*/\1/')"
  major="${ver%%.*}"
  minor="$(printf '%s' "$ver" | cut -d. -f2)"
  if ! [[ "$major" =~ ^[0-9]+$ && "$minor" =~ ^[0-9]+$ ]]; then
    die "无法解析 terraform 版本：$(terraform version | head -n 1)"
  fi
  if (( major < 1 || (major == 1 && minor < 6) )); then
    die "terraform 版本是 ${ver}，本课要求 >= 1.6.0。升级：
  brew uninstall terraform
  brew tap hashicorp/tap
  brew install hashicorp/tap/terraform"
  fi
}

# ---------- 工具函数 ----------

# 跨平台读取权限位：Linux 用 GNU stat，macOS 用 BSD stat
file_mode() {
  if stat -c '%a' "$1" >/dev/null 2>&1; then
    stat -c '%a' "$1"
  else
    stat -f '%Lp' "$1"
  fi
}

# 运行 terraform，输出写入日志；返回 terraform 的退出码
tf() {
  local dir="$1" log="$2"
  shift 2
  terraform -chdir="$dir" "$@" >"$log" 2>&1
}

# 运行 plan -detailed-exitcode，把退出码打印到 stdout
# 0 = 没有变更，1 = 出错，2 = 有变更
plan_rc() {
  local dir="$1" log="$2" rc=0
  terraform -chdir="$dir" plan -input=false -no-color -detailed-exitcode >"$log" 2>&1 || rc=$?
  printf '%s' "$rc"
}

# 精确比较文件内容（包括结尾换行）。用法：same_content <文件> <printf格式串>
same_content() {
  local actual="$1" fmt="$2" expected
  expected="$WORK_ROOT/expected.$$.txt"
  # shellcheck disable=SC2059  # 有意把格式串交给 printf，以解释 \n
  printf "$fmt" >"$expected"
  cmp -s "$expected" "$actual"
}

# 通用前置步骤：标记、格式、复制、init、validate、禁止绝对路径
# 用法：prepare <源目录> <工作目录>
prepare() {
  local src="$1" dst="$2" log="$2.log"

  if [[ ! -f "$src/main.tf" ]]; then
    bad "找不到 $src/main.tf"
    return 1
  fi
  if grep -qx "# $MARKER" "$src/main.tf"; then
    bad "main.tf 第一行还有 \"# $MARKER\"。做完了就删掉它，没做完就继续做。"
    return 1
  fi
  ok "已删除 $MARKER 标记"

  if ! terraform fmt -check -diff -no-color "$src" >"$log" 2>&1; then
    bad "格式不规范：在该目录运行 terraform fmt 即可修复"
    show_log "$log" 20
    return 1
  fi
  ok "terraform fmt -check 通过"

  if grep -Eq 'filename[[:space:]]*=[[:space:]]*"/' "$src/main.tf"; then
    bad "filename 用了绝对路径。必须用 \"\${path.module}/...\""
    return 1
  fi
  if ! grep -q 'path.module' "$src/main.tf"; then
    bad "没有用 path.module 拼文件路径"
    return 1
  fi
  ok "文件路径基于 path.module"

  mkdir -p "$dst"
  cp "$src"/*.tf "$dst"/

  if ! tf "$dst" "$log" init -input=false -no-color; then
    bad "terraform init 失败（provider 的 source/version 写对了吗？网络通吗？）"
    show_log "$log"
    return 1
  fi
  ok "terraform init 成功"

  if ! tf "$dst" "$log" validate -no-color; then
    bad "terraform validate 失败（资源类型、属性名、括号、引号）"
    show_log "$log"
    return 1
  fi
  ok "terraform validate 通过"
}

# 检查首次 plan 的摘要行
expect_plan_summary() {
  local dir="$1" expected="$2" log="$1.plan.log"
  if ! tf "$dir" "$log" plan -input=false -no-color; then
    bad "terraform plan 失败"
    show_log "$log"
    return 1
  fi
  if ! grep -qF "$expected" "$log"; then
    bad "首次 plan 应该是「$expected」，实际是：$(grep -E '^(Plan:|No changes)' "$log" || echo '找不到摘要行')"
    return 1
  fi
  ok "首次 plan：$expected"
}

do_apply() {
  local dir="$1" log="$1.apply.log"
  if ! tf "$dir" "$log" apply -input=false -no-color -auto-approve; then
    bad "terraform apply 失败"
    show_log "$log"
    return 1
  fi
  ok "terraform apply 成功"
}

expect_no_changes() {
  local dir="$1" log="$1.plan2.log" rc
  rc="$(plan_rc "$dir" "$log")"
  if [[ "$rc" != "0" ]]; then
    bad "apply 之后再 plan 应该是 No changes（退出码 0），实际退出码 $rc —— 配置不幂等"
    show_log "$log"
    return 1
  fi
  ok "再次 plan：No changes（幂等）"
}

do_destroy() {
  local dir="$1" log="$1.destroy.log"
  if ! tf "$dir" "$log" destroy -input=false -no-color -auto-approve; then
    bad "terraform destroy 失败"
    show_log "$log"
    return 1
  fi
  ok "terraform destroy 成功"
}

expect_mode() {
  local path="$1" want="$2" got
  got="$(file_mode "$path")"
  if [[ "$got" != "$want" ]]; then
    bad "$(basename "$path") 的权限应该是 0$want，实际是 0$got"
    return 1
  fi
  ok "$(basename "$path") 权限 0$want"
}

# ---------- 第 1 题 ----------
check_1() {
  local src="$SCRIPT_DIR/01-first-apply" dst="$WORK_ROOT/ex1"
  prepare "$src" "$dst" || return 1

  if ! grep -q 'resource[[:space:]]*"local_file"[[:space:]]*"hello"' "$src/main.tf"; then
    bad "没有找到 resource \"local_file\" \"hello\"（资源名必须叫 hello）"
    return 1
  fi
  expect_plan_summary "$dst" "Plan: 1 to add, 0 to change, 0 to destroy." || return 1
  do_apply "$dst" || return 1

  if [[ ! -f "$dst/hello.txt" ]]; then
    bad "apply 之后本目录下没有 hello.txt"
    return 1
  fi
  if ! same_content "$dst/hello.txt" 'Hello, Terraform!\n'; then
    bad "hello.txt 内容不对。期望（含结尾换行）：Hello, Terraform!\\n"
    info "实际内容（cat -e，\$ 表示换行）："
    cat -e "$dst/hello.txt" | sed 's/^/    | /'
    return 1
  fi
  ok "hello.txt 内容完全正确"

  expect_no_changes "$dst" || return 1
  do_destroy "$dst" || return 1
  if [[ -e "$dst/hello.txt" ]]; then
    bad "destroy 之后 hello.txt 还在"
    return 1
  fi
  ok "destroy 后 hello.txt 已删除"
}

# ---------- 第 2 题 ----------
check_2() {
  local src="$SCRIPT_DIR/02-fix-broken" dst="$WORK_ROOT/ex2"
  prepare "$src" "$dst" || return 1

  expect_plan_summary "$dst" "Plan: 1 to add, 0 to change, 0 to destroy." || return 1
  do_apply "$dst" || return 1

  local conf="$dst/output/app.conf"
  if [[ ! -f "$conf" ]]; then
    bad "apply 之后没有生成 output/app.conf（路径要在本目录下）"
    return 1
  fi
  if ! same_content "$conf" 'env=dev\nport=8080\n'; then
    bad "app.conf 内容不对。期望两行 env=dev / port=8080，且以换行结尾"
    info "实际内容（cat -e，\$ 表示换行）："
    cat -e "$conf" | sed 's/^/    | /'
    return 1
  fi
  ok "app.conf 内容完全正确"

  expect_mode "$conf" "640" || return 1
  expect_mode "$dst/output" "750" || return 1
  expect_no_changes "$dst" || return 1
  do_destroy "$dst" || return 1
  if [[ -e "$conf" ]]; then
    bad "destroy 之后 app.conf 还在"
    return 1
  fi
  ok "destroy 后 app.conf 已删除"
}

# ---------- 第 3 题 ----------
check_gitignore() {
  local gi="$SCRIPT_DIR/.gitignore" repo="$WORK_ROOT/gitignore-test" p rc=0

  if [[ ! -f "$gi" ]]; then
    bad "课程根目录下没有 .gitignore"
    return 1
  fi
  if grep -qx "# $MARKER" "$gi"; then
    bad ".gitignore 第一行还有 \"# $MARKER\""
    return 1
  fi

  mkdir -p "$repo"
  git init -q "$repo"
  cp "$gi" "$repo/.gitignore"

  for p in \
    "01-first-apply/.terraform/providers/registry.terraform.io/hashicorp/local/2.5.2/darwin_arm64/terraform-provider-local" \
    "03-mini-project/terraform.tfstate" \
    "03-mini-project/terraform.tfstate.backup" \
    "02-fix-broken/terraform.tfstate.1733212345.backup" \
    "crash.log"; do
    if ! git -C "$repo" check-ignore -q --no-index "$p"; then
      bad ".gitignore 没有忽略：$p"
      rc=1
    fi
  done

  for p in "01-first-apply/.terraform.lock.hcl" "03-mini-project/main.tf"; do
    if git -C "$repo" check-ignore -q --no-index "$p"; then
      bad ".gitignore 错误地忽略了：$p（它必须提交到 git）"
      rc=1
    fi
  done

  if (( rc == 0 )); then
    ok ".gitignore 规则正确（忽略 .terraform/ 和 state，保留 lock 文件）"
  fi
  return "$rc"
}

check_3() {
  local src="$SCRIPT_DIR/03-mini-project" dst="$WORK_ROOT/ex3"
  prepare "$src" "$dst" || return 1

  if ! grep -Eq 'required_version[[:space:]]*=[[:space:]]*">= 1\.6\.0"' "$src/main.tf"; then
    bad "terraform 块里缺少 required_version = \">= 1.6.0\""
    return 1
  fi
  if ! grep -q '"hashicorp/local"' "$src/main.tf"; then
    bad "没有声明 source = \"hashicorp/local\""
    return 1
  fi
  ok "terraform 块声明了版本约束和 provider 来源"

  expect_plan_summary "$dst" "Plan: 2 to add, 0 to change, 0 to destroy." || return 1
  do_apply "$dst" || return 1

  local readme="$dst/ops/README.txt" owner="$dst/ops/owner.txt"
  if [[ ! -f "$readme" || ! -f "$owner" ]]; then
    bad "apply 之后 ops/README.txt 或 ops/owner.txt 不存在"
    return 1
  fi
  if ! same_content "$readme" 'This directory is managed by Terraform. Do not edit by hand.\n'; then
    bad "README.txt 内容不对"
    cat -e "$readme" | sed 's/^/    | /'
    return 1
  fi
  if ! same_content "$owner" 'owner=platform-team\n'; then
    bad "owner.txt 内容不对"
    cat -e "$owner" | sed 's/^/    | /'
    return 1
  fi
  ok "两个文件内容完全正确"

  expect_mode "$readme" "644" || return 1
  expect_mode "$owner" "644" || return 1
  expect_mode "$dst/ops" "755" || return 1
  expect_no_changes "$dst" || return 1

  # 漂移实验：模拟有人手改文件
  printf 'owner=hacker\n' >"$owner"
  local rc log="$dst.drift.log"
  rc="$(plan_rc "$dst" "$log")"
  if [[ "$rc" != "2" ]]; then
    bad "手改 owner.txt 后，plan 应该检测到变更（退出码 2），实际退出码 $rc"
    show_log "$log"
    return 1
  fi
  if ! grep -q 'local_file.owner will be created' "$log"; then
    bad "漂移后的 plan 应该显示 local_file.owner will be created"
    show_log "$log"
    return 1
  fi
  ok "漂移检测：手改 owner.txt 后 plan 发现了差异"

  do_apply "$dst" || return 1
  if ! same_content "$owner" 'owner=platform-team\n'; then
    bad "再次 apply 后 owner.txt 没有恢复"
    return 1
  fi
  ok "再次 apply 后 owner.txt 恢复为期望状态"

  do_destroy "$dst" || return 1
  if [[ -e "$readme" || -e "$owner" ]]; then
    bad "destroy 之后 ops/ 下的文件还在"
    return 1
  fi
  ok "destroy 后两个文件都已删除"

  check_gitignore || return 1
}

# ---------- 主流程 ----------
run_one() {
  local n="$1" title="$2"
  printf '\n\033[1m[第 %s 题] %s\033[0m\n' "$n" "$title"
  if "check_$n"; then
    PASS=$((PASS + 1))
  else
    FAIL=$((FAIL + 1))
  fi
}

main() {
  local which="${1:-all}"
  case "$which" in
    1 | 2 | 3 | all) ;;
    *)
      echo "用法：$0 [1|2|3]" >&2
      exit 2
      ;;
  esac

  require_tools

  WORK_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/day04-check.XXXXXX")"
  # 三道题共用一个 provider 缓存，只下载一次；如果你自己设置了缓存目录就用你的
  export TF_PLUGIN_CACHE_DIR="${TF_PLUGIN_CACHE_DIR:-$WORK_ROOT/plugin-cache}"
  mkdir -p "$TF_PLUGIN_CACHE_DIR"
  export TF_IN_AUTOMATION=1

  if [[ "$which" == "all" || "$which" == "1" ]]; then run_one 1 "第一次 init/plan/apply/destroy"; fi
  if [[ "$which" == "all" || "$which" == "2" ]]; then run_one 2 "修好坏掉的配置"; fi
  if [[ "$which" == "all" || "$which" == "3" ]]; then run_one 3 "ops 目录 + 漂移 + .gitignore"; fi

  printf '\n结果：\033[32m%d 通过\033[0m，\033[31m%d 未通过\033[0m\n' "$PASS" "$FAIL"
  if (( FAIL > 0 )); then
    exit 1
  fi
  echo "全部通过。提交吧。"
}

main "$@"
