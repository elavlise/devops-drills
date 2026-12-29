#!/usr/bin/env bash
# ------------------------------------------------------------------
# Day 22 自动检查：Terraform 第 4 课 · outputs 与 locals
# 用法：在 day22-terraform-outputs-locals 文件夹里运行 ./check.sh
# 兼容 macOS 自带的 bash 3.2
# ------------------------------------------------------------------
set -euo pipefail

cd "$(dirname "$0")"

# 练习 2 的敏感变量：练习用假密码，通过环境变量传给 var.db_password
export TF_VAR_db_password='practice-only'
export TF_IN_AUTOMATION=1

if ! command -v terraform >/dev/null 2>&1; then
  echo "✗ 没找到 terraform 命令。安装方法：" >&2
  echo "    brew tap hashicorp/tap && brew install hashicorp/tap/terraform" >&2
  exit 1
fi

LOG="$(mktemp)"
EXPECTED="$(mktemp)"
trap 'rm -f "$LOG" "$EXPECTED"' EXIT

PASS=0
FAIL=0

ok() { echo "  ✓ $1"; }
bad() { echo "  ✗ $1"; }

# 打印 terraform 的报错：从第一个 Error: 开始显示 20 行；没有 Error: 就显示最后 20 行
show_log() {
  echo "    ---- terraform 的原始报错 ----"
  if grep -q 'Error:' "$LOG"; then
    awk '/Error:/ { p = 1 } p' "$LOG" | head -n 20 | sed 's/^/    | /'
  else
    tail -n 20 "$LOG" | sed 's/^/    | /'
  fi
}

# 读取一个 output 的原始值（不带引号）；读不到就返回空字符串
out_raw() {
  terraform -chdir="$1" output -raw "$2" 2>/dev/null || true
}

# 去掉注释行后的代码（避免把 TODO 注释里的文字当成你写的代码）
code_only() {
  grep -v '^[[:space:]]*#' "$1" || true
}

# 找出没有 description 的 output 块，打印它们的名字
outputs_missing_description() {
  awk '
    /^output "/ { name = $2; gsub(/"/, "", name); inblk = 1; hasdesc = 0; next }
    inblk && /^[[:space:]]*description[[:space:]]*=/ { hasdesc = 1 }
    inblk && /^}/ { if (!hasdesc) print name; inblk = 0 }
  ' "$1"
}

# init → validate → fmt 三连。任何一步失败都说明原因并返回 1
prepare() {
  local dir="$1"
  if ! terraform -chdir="$dir" init -input=false -no-color >"$LOG" 2>&1; then
    bad "terraform init 失败：代码有错（看下面 Error: 那一行和 on main.tf line N，去第 N 行改），或者没联网下载不到 provider"
    show_log
    return 1
  fi
  if ! terraform -chdir="$dir" validate -no-color >"$LOG" 2>&1; then
    bad "terraform validate 失败：看下面报错里的 Error: 那一行和 on main.tf line N，去第 N 行改"
    show_log
    return 1
  fi
  if ! terraform -chdir="$dir" fmt -check >"$LOG" 2>&1; then
    bad "格式不规范（fmt -check 不通过）：运行  terraform -chdir=$dir fmt  会自动帮你对齐，然后再跑 check"
    return 1
  fi
  ok "init / validate / fmt 全部通过"
}

# 统一的 apply；第 2 个参数起是额外参数（比如 -var env=prod）
apply() {
  local dir="$1"
  shift
  if ! terraform -chdir="$dir" apply -auto-approve -input=false -no-color "$@" >"$LOG" 2>&1; then
    bad "terraform apply $* 失败"
    show_log
    return 1
  fi
}

destroy() {
  local dir="$1"
  shift
  terraform -chdir="$dir" destroy -auto-approve -input=false -no-color "$@" >"$LOG" 2>&1 \
    || echo "  ! 提示：清理（destroy）失败，不影响判分，可手动运行 terraform -chdir=$dir destroy"
}

# ------------------------------------------------------------------
check_ex1() {
  local dir="ex1-outputs" got missing
  echo "练习 1：locals 拼名字 + output"
  prepare "$dir" || return 1

  missing="$(outputs_missing_description "$dir/main.tf")"
  if [ -n "$missing" ]; then
    bad "这些 output 缺少 description：$missing（每个 output 都要写一句 description = \"...\"）"
    return 1
  fi

  apply "$dir" || return 1
  got="$(out_raw "$dir" name_prefix)"
  if [ "$got" != "billing-dev" ]; then
    bad "默认运行时 output name_prefix 应该是 billing-dev，实际是「$got」。检查 TODO 1 的插值写法：\"\${var.app_name}-\${var.env}\""
    destroy "$dir"
    return 1
  fi
  got="$(out_raw "$dir" app_id)"
  if [ -z "$got" ]; then
    bad "output app_id 是空的。TODO 3 的 value 应该写 terraform_data.app.id"
    destroy "$dir"
    return 1
  fi
  ok "默认运行：name_prefix = billing-dev，app_id = $got"

  apply "$dir" -var env=prod || return 1
  got="$(out_raw "$dir" name_prefix)"
  destroy "$dir" -var env=prod
  if [ "$got" != "billing-prod" ]; then
    bad "传 -var env=prod 时 name_prefix 应该是 billing-prod，实际是「$got」。你是不是把 billing-dev 写死了？要引用 var.env"
    return 1
  fi
  ok "传 -var env=prod：name_prefix = billing-prod（说明没写死）"
}

# ------------------------------------------------------------------
check_ex2() {
  local dir="ex2-fix" got
  echo "练习 2：改错"

  if grep -q 'nonsensitive' <<<"$(code_only "$dir/main.tf")"; then
    bad "不许用 nonsensitive() 绕过 BUG 4：那等于把密码明文打出来。正确改法是给 output 加 sensitive = true"
    return 1
  fi

  prepare "$dir" || return 1
  apply "$dir" || return 1

  got="$(out_raw "$dir" app_name)"
  if [ "$got" != "shop-prod" ]; then
    bad "output app_name 应该是 shop-prod，实际是「$got」。只改 BUG 标出的地方，不要动别的值"
    destroy "$dir"
    return 1
  fi
  ok "app_name = shop-prod"

  terraform -chdir="$dir" output -no-color >"$LOG" 2>&1 || true
  if ! grep -q '^db_connection = <sensitive>$' "$LOG"; then
    bad "terraform output 里 db_connection 应该显示成 <sensitive>（被遮住）。BUG 4 要加的参数是 sensitive = true"
    destroy "$dir"
    return 1
  fi
  ok "db_connection 在列表里显示为 <sensitive>"

  got="$(out_raw "$dir" db_connection)"
  destroy "$dir"
  if [ "$got" != "postgres://app:practice-only@db.internal:5432/shop" ]; then
    bad "output -raw db_connection 的值不对，实际是「$got」。不要改连接串本身"
    return 1
  fi
  ok "output -raw db_connection 能拿到完整连接串"
}

# ------------------------------------------------------------------
# 检查生成的配置文件：$1 目录，$2 env，$3 期望的日志级别
check_ex3_env() {
  local dir="$1" env="$2" level="$3" file got
  file="$dir/orders-$env.env"

  if [ ! -f "$file" ]; then
    bad "env=$env 时应该生成文件 $file，但它不存在。检查 TODO 3 的 config_filename：\"\${path.module}/\${local.name_prefix}.env\""
    return 1
  fi

  printf 'APP_NAME=orders-%s\nPORT=8080\nLOG_LEVEL=%s\n' "$env" "$level" >"$EXPECTED"
  if ! cmp -s "$EXPECTED" "$file"; then
    bad "env=$env 时 $file 的内容不对。下面 - 开头是期望，+ 开头是你生成的（注意每行末尾的 \\n 和等号两边不能有空格）："
    diff -u "$EXPECTED" "$file" | tail -n +3 | sed 's/^/    | /' || true
    return 1
  fi

  got="$(out_raw "$dir" config_path)"
  case "$got" in
    *"orders-$env.env") ;;
    *)
      bad "output config_path 应该以 orders-$env.env 结尾，实际是「$got」。TODO 6 的 value 应该是 local_file.config.filename"
      return 1
      ;;
  esac

  got="$(out_raw "$dir" log_level)"
  if [ "$got" != "$level" ]; then
    bad "env=$env 时 output log_level 应该是 $level，实际是「$got」。TODO 2 应该写 local.log_levels[var.env]"
    return 1
  fi

  got="$(out_raw "$dir" config_id)"
  if [ -z "$got" ]; then
    bad "output config_id 是空的。TODO 7 的 value 应该是 local_file.config.id"
    return 1
  fi
  ok "env=$env：文件内容、config_path、log_level、config_id 全部正确"
}

check_ex3() {
  local dir="ex3-config-file" count missing
  echo "练习 3：用 locals 生成配置文件"

  count="$(code_only "$dir/main.tf" | grep -o 'local\.name_prefix' | wc -l | tr -d ' ')"
  if [ "$count" -lt 2 ]; then
    bad "local.name_prefix 只被引用了 $count 次，要求至少 2 次（文件名里一次、APP_NAME= 那行一次）。不要在别处重新拼 \"\${var.app_name}-\${var.env}\""
    return 1
  fi
  if ! grep -q 'file_permission[[:space:]]*=[[:space:]]*"0644"' <<<"$(code_only "$dir/main.tf")"; then
    bad "local_file 里没找到 file_permission = \"0644\"（不写的话默认 0777，谁都能改这个文件）"
    return 1
  fi
  missing="$(outputs_missing_description "$dir/main.tf")"
  if [ -n "$missing" ]; then
    bad "这些 output 缺少 description：$missing"
    return 1
  fi
  ok "硬性要求：name_prefix 复用 $count 次、file_permission 0644、output 都有 description"

  prepare "$dir" || return 1

  apply "$dir" || return 1
  if ! check_ex3_env "$dir" dev debug; then
    destroy "$dir"
    return 1
  fi

  apply "$dir" -var env=prod || return 1
  if ! check_ex3_env "$dir" prod warn; then
    destroy "$dir" -var env=prod
    return 1
  fi
  destroy "$dir" -var env=prod
}

# ------------------------------------------------------------------
for ex in check_ex1 check_ex2 check_ex3; do
  if "$ex"; then
    PASS=$((PASS + 1))
  else
    FAIL=$((FAIL + 1))
  fi
  echo
done

echo "结果：$PASS 题通过，$FAIL 题未通过（共 3 题）"
if [ "$FAIL" -eq 0 ]; then
  echo "全部通过。git add / commit / push 吧。"
else
  exit 1
fi
