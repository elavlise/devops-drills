
#!/usr/bin/env bash
# Day 16 检查器：Terraform 第 3 课 · variables、类型、validation
# 用法：在本课目录里运行  ./check.sh      （只查某一题：./check.sh 2）
# 兼容 macOS 自带 bash 3.2
set -euo pipefail

cd "$(dirname "$0")"

if ! command -v terraform >/dev/null 2>&1; then
  echo "✗ 没找到 terraform。安装：" >&2
  echo "    brew tap hashicorp/tap && brew install hashicorp/tap/terraform" >&2
  exit 1
fi

export TF_IN_AUTOMATION=1
export TF_INPUT=0

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT
LOG="$TMP_DIR/tf.log"

PASS=0
FAIL=0
ONLY="${1:-}"

# fail <题号> <原因...>：打印失败原因并计数
fail() {
  local ex="$1"
  shift
  echo "  ✗ 练习 $ex：$*"
  FAIL=$((FAIL + 1))
}

ok() {
  echo "  ✓ 练习 $1：$2"
  PASS=$((PASS + 1))
}

# tf <目录> <参数...>：在指定目录跑 terraform，输出写进 LOG，返回 terraform 的退出码
tf() {
  local dir="$1"
  shift
  terraform -chdir="$dir" "$@" -no-color >"$LOG" 2>&1
}

show_log() {
  sed 's/^/      | /' "$LOG" | tail -n 25
}

# 公共前置步骤：fmt → init → validate。任何一步失败返回 1
prepare() {
  local ex="$1" dir="$2"
  if ! terraform fmt -check -diff "$dir" >"$LOG" 2>&1; then
    fail "$ex" "格式不规范。先在 $dir 里运行 terraform fmt，再重新检查。差异如下："
    show_log
    return 1
  fi
  if ! tf "$dir" init -input=false; then
    fail "$ex" "terraform init 失败（网络问题或 terraform{} 块写坏了）。输出："
    show_log
    return 1
  fi
  if ! tf "$dir" validate; then
    fail "$ex" "terraform validate 不通过，语法或类型有错。输出："
    show_log
    return 1
  fi
  return 0
}

# expect_file <题号> <文件> <期望内容>：逐字比对生成的文件
expect_file() {
  local ex="$1" file="$2" expected="$3"
  if [[ ! -f "$file" ]]; then
    fail "$ex" "apply 之后没有生成 $file"
    return 1
  fi
  printf '%s\n' "$expected" >"$TMP_DIR/expected"
  if ! diff -u "$TMP_DIR/expected" "$file" >"$LOG"; then
    fail "$ex" "$file 内容不对（- 是期望，+ 是你生成的）："
    show_log
    return 1
  fi
  return 0
}

# must_reject <题号> <目录> <说明> <参数...>：plan 必须失败
must_reject() {
  local ex="$1" dir="$2" why="$3"
  shift 3
  if tf "$dir" plan -input=false "$@"; then
    fail "$ex" "传入 $* 时 plan 居然成功了 —— $why"
    return 1
  fi
  return 0
}

# must_accept <题号> <目录> <说明> <参数...>：plan 必须成功
must_accept() {
  local ex="$1" dir="$2" why="$3"
  shift 3
  if ! tf "$dir" plan -input=false "$@"; then
    fail "$ex" "传入 $* 时 plan 失败了 —— $why。输出："
    show_log
    return 1
  fi
  return 0
}

check_ex1() {
  local d="exercise1"
  echo "练习 1：声明变量类型与默认值、引用变量"
  prepare 1 "$d" || return 0
  # 只看非注释行：TODO 说明注释里本身就写着 __TODO_x__，不能算
  if grep -Eq '^[[:space:]]*[^#[:space:]].*__TODO_' "$d/main.tf"; then
    fail 1 "content 里还有 __TODO_x__ 占位符没替换（TODO 6~8）"
    return 0
  fi
  if ! tf "$d" apply -auto-approve -input=false; then
    fail 1 "terraform apply 失败。输出："
    show_log
    return 0
  fi
  expect_file 1 "$d/out/app.conf" "app=web
replicas=2
debug=false
first_port=80
owner=platform-team
db=db.internal:5432" || return 0

  must_reject 1 "$d" "replicas 的 type 应该是 number，number 不接受 abc（TODO 2）" -var 'replicas=abc' || return 0
  must_reject 1 "$d" "debug 的 type 应该是 bool，bool 不接受 maybe（TODO 3）" -var 'debug=maybe' || return 0
  must_reject 1 "$d" "ports 的 type 应该是 list(number)，数字列表不接受 \"a\"（TODO 4）" -var 'ports=["a"]' || return 0
  if ! grep -Eq 'type[[:space:]]*=[[:space:]]*map\(string\)' "$d/main.tf"; then
    fail 1 "tags 的 type 应该写成 map(string)（TODO 5）"
    return 0
  fi
  ok 1 "类型约束生效，生成内容正确"
}

check_ex2() {
  local d="exercise2"
  echo "练习 2：改错（4 处）"
  prepare 2 "$d" || return 0
  if ! tf "$d" apply -auto-approve -input=false; then
    fail 2 "terraform apply 失败 —— 多半是 BUG 4（terraform.tfvars 里的值类型）还没修。输出："
    show_log
    return 0
  fi
  expect_file 2 "$d/out/env.txt" "environment=dev
instance_count=3
allowed_cidrs=10.0.0.0/8,192.168.0.0/16" || return 0
  must_reject 2 "$d" "environment 的 validation 没起作用，检查 BUG 2 是否修对、validation 是否被删" -var 'environment=test' || return 0
  ok 2 "4 处错误已修复，validation 生效"
}

check_ex3() {
  local d="exercise3"
  echo "练习 3：手写 validation 与 prod.tfvars"
  prepare 3 "$d" || return 0
  if [[ ! -f "$d/prod.tfvars" ]]; then
    fail 3 "没找到 $d/prod.tfvars（TODO 4）"
    return 0
  fi
  local blocks
  blocks="$(grep -Ec '^[[:space:]]*validation[[:space:]]*\{' "$d/main.tf" || true)"
  if [[ "$blocks" -lt 3 ]]; then
    fail 3 "main.tf 里每个变量至少要有 1 个 validation 块（TODO 1~3），现在一共只有 $blocks 个"
    return 0
  fi

  local base="-var-file=dev.tfvars"
  must_reject 3 "$d" "environment 只能是 dev/staging/prod（TODO 1）" "$base" -var 'environment=test' || return 0
  must_reject 3 "$d" "contains 区分大小写，Prod 必须被拦（TODO 1）" "$base" -var 'environment=Prod' || return 0
  must_accept 3 "$d" "staging 是合法环境（TODO 1）" "$base" -var 'environment=staging' || return 0
  must_reject 3 "$d" "replicas 下限是 1（TODO 2）" "$base" -var 'replicas=0' || return 0
  must_reject 3 "$d" "replicas 上限是 10（TODO 2）" "$base" -var 'replicas=11' || return 0
  must_accept 3 "$d" "10 是合法边界值，注意用 <= 而不是 <（TODO 2）" "$base" -var 'replicas=10' || return 0
  must_reject 3 "$d" "app_name 至少 3 个字符（TODO 3）" "$base" -var 'app_name=ab' || return 0
  must_reject 3 "$d" "app_name 最多 20 个字符（TODO 3）" "$base" -var 'app_name=a-very-long-application-name' || return 0
  must_reject 3 "$d" "app_name 必须全小写，用 lower() 比较（TODO 3）" "$base" -var 'app_name=Shop-api' || return 0
  must_accept 3 "$d" "abc 正好 3 个字符，是合法边界值，注意用 >= 而不是 >（TODO 3）" "$base" -var 'app_name=abc' || return 0

  if ! tf "$d" apply -auto-approve -input=false -var-file=dev.tfvars; then
    fail 3 "用 dev.tfvars apply 失败。输出："
    show_log
    return 0
  fi
  expect_file 3 "$d/out/dev.txt" "app=shop-api
env=dev
replicas=1" || return 0

  if ! tf "$d" apply -auto-approve -input=false -var-file=prod.tfvars; then
    fail 3 "用 prod.tfvars apply 失败，检查 prod.tfvars 的写法和值。输出："
    show_log
    return 0
  fi
  expect_file 3 "$d/out/prod.txt" "app=shop-api
env=prod
replicas=3" || return 0
  ok 3 "7 个非法值全部拦截，边界值放行，dev/prod 都能部署"
}

for n in 1 2 3; do
  if [[ -z "$ONLY" || "$ONLY" == "$n" ]]; then
    "check_ex$n"
    echo
  fi
done

echo "结果：通过 $PASS，失败 $FAIL"
if [[ "$FAIL" -gt 0 ]]; then
  exit 1
fi
echo "全部通过。提交：git add . && git commit -m \"day16 terraform variables\" && git push"
