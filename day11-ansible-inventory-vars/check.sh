#!/usr/bin/env bash
# Day 11 · Ansible 第 2 课 · inventory 分组与 group_vars/host_vars —— 自动检查
# 用法（在仓库根目录或本目录都行）：bash day11-ansible-inventory-vars/check.sh
# 兼容 macOS 自带 bash 3.2。
set -euo pipefail

cd "$(dirname "$0")"

# inventory 解析失败时默认只是 WARNING、退出码还是 0 —— 检查时一律当成失败
export ANSIBLE_INVENTORY_UNPARSED_FAILED=True
export ANSIBLE_NOCOLOR=1
export ANSIBLE_DEPRECATION_WARNINGS=False
export ANSIBLE_LOCALHOST_WARNING=False
# 注意：脚本先 cd 到本目录，所以仓库里其他课的 ansible.cfg 不会被读到

if ! command -v ansible >/dev/null 2>&1 || ! command -v ansible-inventory >/dev/null 2>&1; then
  echo "缺少 ansible / ansible-inventory 命令。安装：brew install ansible" >&2
  exit 2
fi

TOTAL_FAIL=0
EX_FAIL=0

ok()  { echo "  ✓ $1"; }
bad() { echo "  ✗ $1"; EX_FAIL=1; }

# 打印 ansible 报错里最有用的那一行
first_error() {
  grep -E 'Failed to parse inventory:|ERROR|Could not process|Syntax Error|mapping values' "$1" | head -n 2 | cut -c1-220 || true
}

# inventory_ok <inventory 文件> ：能否被解析
inventory_ok() {
  local inv="$1" errf
  errf="$(mktemp)"
  if ansible-inventory -i "$inv" --list >/dev/null 2>"$errf"; then
    rm -f "$errf"
    return 0
  fi
  echo "    ansible 的报错："
  first_error "$errf" | while IFS= read -r line; do echo "      $line"; done
  rm -f "$errf"
  return 1
}

# hosts_of <inventory> <模式> ：输出匹配到的主机，排序后用空格连接
hosts_of() {
  ansible -i "$1" "$2" --list-hosts 2>/dev/null | grep -v 'hosts (' | tr -d ' ' | grep -v '^$' | sort | tr '\n' ' ' | tr -s ' ' | cut -c1-200 || true
}

# expect_hosts <题号说明> <inventory> <模式> <期望(排序后空格连接，末尾带空格)>
expect_hosts() {
  local label="$1" inv="$2" pat="$3" want="$4" got
  got="$(hosts_of "$inv" "$pat")"
  if [ "$got" = "$want" ]; then
    ok "$label：'$pat' = ${want% }"
  else
    bad "$label：'$pat' 应该是 [${want% }]，实际是 [${got% }]"
  fi
}

# host_vars_yaml <inventory> <主机> ：合并后的变量（YAML）
host_vars_yaml() {
  ansible-inventory -i "$1" --host "$2" --yaml 2>&1
}

# expect_var <题号说明> <inventory> <主机> <期望的整行，如 app_env: prod> <失败提示>
expect_var() {
  local label="$1" inv="$2" host="$3" want="$4" hint="$5" out
  if ! out="$(host_vars_yaml "$inv" "$host")"; then
    if printf '%s\n' "$out" | grep -q 'Could not match supplied host pattern'; then
      bad "$label：inventory 里找不到主机 $host —— 先把分组的 TODO 写对（主机名要一字不差）"
    else
      bad "$label：读取 $host 的变量时 ansible 报错 → $(printf '%s\n' "$out" | grep -E 'ERROR|Could not' | head -n 1 | cut -c1-200)"
    fi
    return 0
  fi
  if printf '%s\n' "$out" | grep -qxF "$want"; then
    ok "$label：$host 的 $want"
  else
    local key cur
    key="$(printf '%s' "$want" | cut -d: -f1)"
    cur="$(printf '%s\n' "$out" | grep "^${key}:" || true)"
    if [ -z "$cur" ]; then
      bad "$label：$host 没有拿到变量 $key（应为 $want）。$hint"
    else
      bad "$label：$host 的变量是「$cur」，应为「$want」。$hint"
    fi
  fi
}

# expect_no_var <题号说明> <inventory> <主机> <变量名> <失败提示>
expect_no_var() {
  local label="$1" inv="$2" host="$3" key="$4" hint="$5" out
  out="$(host_vars_yaml "$inv" "$host" || true)"
  if printf '%s\n' "$out" | grep -q "^${key}:"; then
    bad "$label：$host 不应该有变量 $key。$hint"
  else
    ok "$label：$host 没有 $key（正确，变量没有乱放）"
  fi
}

# read_pattern <文件> <键名>
read_pattern() {
  grep "^$2=" "$1" | head -n 1 | cut -d= -f2- | tr -d "\"' " || true
}

finish_ex() {
  if [ "$EX_FAIL" -eq 0 ]; then
    echo "  → $1 通过 ✓"
  else
    echo "  → $1 未通过 ✗"
    TOTAL_FAIL=$((TOTAL_FAIL + 1))
  fi
  EX_FAIL=0
  echo
}

# ------------------------------------------------------------
echo "== 练习 1：INI inventory 分组 + group_vars/host_vars + 主机模式 =="
INV1="ex1/inventory.ini"
if inventory_ok "$INV1"; then
  ok "inventory.ini 能被 Ansible 解析"
  expect_hosts "TODO 1" "$INV1" "prod_web" "web1 web2 "
  expect_hosts "TODO 2" "$INV1" "prod" "db1 web1 web2 "
  expect_hosts "web 组没被改坏" "$INV1" "web" "stg-web1 web1 web2 "
  expect_var "TODO 3" "$INV1" "web1" "app_env: prod" "检查 ex1/group_vars/prod.yml 是否写成 app_env: prod（冒号后有空格）。"
  expect_var "TODO 3" "$INV1" "db1" "app_env: prod" "db1 在 prod_db → prod 里，应该继承 prod.yml；先确认 TODO 2 写对了。"
  expect_no_var "TODO 3" "$INV1" "stg-web1" "app_env" "app_env 只能写在 group_vars/prod.yml，不要写进 all.yml。"
  expect_var "TODO 4" "$INV1" "db1" "db_role: primary" "检查 ex1/host_vars/db1.yml。"
  expect_no_var "TODO 4" "$INV1" "web1" "db_role" "db_role 只属于 db1 这一台，应写在 host_vars/db1.yml。"

  P1="$(read_pattern ex1/patterns.txt P1)"
  P2="$(read_pattern ex1/patterns.txt P2)"
  if [ -z "$P1" ]; then
    bad "TODO 5：P1 还是空的"
  elif ! printf '%s' "$P1" | grep -q ':&'; then
    bad "TODO 5：P1 必须用交集写法 :&（例如 组A:&组B），你写的是 $P1"
  elif printf '%s' "$P1" | grep -qE 'web1|web2|db1|stg-web1'; then
    bad "TODO 5：P1 只能用组名，不要直接写主机名"
  else
    expect_hosts "TODO 5" "$INV1" "$P1" "web1 web2 "
  fi
  if [ -z "$P2" ]; then
    bad "TODO 6：P2 还是空的"
  elif ! printf '%s' "$P2" | grep -q ':!'; then
    bad "TODO 6：P2 必须用排除写法 :!（例如 组A:!组B），你写的是 $P2"
  elif printf '%s' "$P2" | grep -qE 'web1|web2|db1|stg-web1'; then
    bad "TODO 6：P2 只能用组名，不要直接写主机名"
  else
    expect_hosts "TODO 6" "$INV1" "$P2" "stg-web1 "
  fi
else
  bad "ex1/inventory.ini 解析失败（看上面的报错；最常见：组名拼错、children 里写了不存在的组）"
fi
finish_ex "练习 1"

# ------------------------------------------------------------
echo "== 练习 2：改错（4 个 BUG） =="
INV2="ex2/inventory.ini"
if inventory_ok "$INV2"; then
  ok "BUG 1 + BUG 2：inventory.ini 能被解析"
  expect_hosts "BUG 2" "$INV2" "prod" "db1 web1 web2 "
  expect_var "BUG 1" "$INV2" "web1" "ansible_host: 10.0.1.11" "INI 行内变量是 key=value，等号两边不能有空格。"
else
  bad "inventory.ini 解析失败 → 看上面的报错：'Expected key=value' 是 BUG 1，'undefined group' 是 BUG 2"
fi
if [ -f ex2/host_vars/web-1.yml ]; then
  bad "BUG 3：ex2/host_vars/web-1.yml 还在。文件名必须等于主机名 web1 → 用 mv 改名"
elif [ ! -f ex2/host_vars/web1.yml ]; then
  bad "BUG 3：找不到 ex2/host_vars/web1.yml（改名后的文件名必须正好是 web1.yml）"
else
  ok "BUG 3：host_vars/web1.yml 文件名正确"
  if inventory_ok "$INV2" >/dev/null 2>&1; then
    expect_var "BUG 3" "$INV2" "web1" "max_conn: 200" "文件内容别改，只改文件名。"
  fi
fi
if inventory_ok "$INV2" >/dev/null 2>&1; then
  expect_var "BUG 4" "$INV2" "web1" "http_port: 8080" "YAML 是「key: value」（冒号 + 空格）；端口别加引号，否则会变成字符串 '8080'。"
else
  bad "BUG 4：inventory 还没修好，无法检查 group_vars/web.yml（先修 BUG 1、2）"
fi
finish_ex "练习 2"

# ------------------------------------------------------------
echo "== 练习 3：YAML inventory + 变量优先级 =="
INV3="ex3/inventory.yml"
if grep -qE '^[[:space:]]*vars:' "$INV3"; then
  bad "规则：inventory.yml 里不许写 vars:，变量要放到 group_vars/ 和 host_vars/"
fi
if grep -q "$(printf '\t')" "$INV3"; then
  bad "规则：inventory.yml 里有 Tab 字符，YAML 只能用空格缩进"
fi
if inventory_ok "$INV3"; then
  ok "inventory.yml 能被 Ansible 解析"
  expect_hosts "TODO 1" "$INV3" "web" "prod-web1 prod-web2 stg-web1 "
  expect_hosts "TODO 2" "$INV3" "db" "prod-db1 "
  expect_hosts "TODO 3" "$INV3" "staging" "stg-web1 "
  expect_hosts "TODO 4" "$INV3" "prod" "prod-db1 prod-web1 prod-web2 "

  GROUPS_FAIL="$EX_FAIL"

  # 只允许 prod-web2 有 host_vars
  extra="$(find ex3/host_vars -type f ! -name 'prod-web2.yml' | head -n 1)"
  if [ -n "$extra" ]; then
    bad "规则：只允许 prod-web2 有 host_vars，多出来的文件：$extra（这个值应该放到组变量里）"
  fi
  if [ -f ex3/group_vars/web.yml ]; then
    bad "规则：这题用不到 group_vars/web.yml，变量请按表格放到 all/prod/staging/db"
  fi
  if ! grep -qE '^log_level: *info *$' ex3/group_vars/all.yml || ! grep -qE '^app_port: *8080 *$' ex3/group_vars/all.yml; then
    bad "TODO 5：group_vars/all.yml 里应该有默认值 log_level: info 和 app_port: 8080"
  fi

  H="想想：这个值是全体默认（all.yml）、组共有（<组名>.yml），还是只有这台特殊（host_vars）？"
  if [ "$GROUPS_FAIL" -ne 0 ]; then
    echo "  … 分组（TODO 1-4）还没写对，变量表格的逐项检查先跳过"
  else
  expect_var "env_name" "$INV3" "stg-web1"  "env_name: staging" "$H"
  expect_var "env_name" "$INV3" "prod-web1" "env_name: prod"    "$H"
  expect_var "env_name" "$INV3" "prod-web2" "env_name: prod"    "$H"
  expect_var "env_name" "$INV3" "prod-db1"  "env_name: prod"    "$H"
  expect_var "log_level" "$INV3" "stg-web1"  "log_level: info"  "$H"
  expect_var "log_level" "$INV3" "prod-web1" "log_level: warn"  "$H"
  expect_var "log_level" "$INV3" "prod-web2" "log_level: debug" "$H"
  expect_var "log_level" "$INV3" "prod-db1"  "log_level: warn"  "$H"
  expect_var "app_port" "$INV3" "stg-web1"  "app_port: 8080" "$H"
  expect_var "app_port" "$INV3" "prod-web1" "app_port: 8080" "$H"
  expect_var "app_port" "$INV3" "prod-web2" "app_port: 8080" "$H"
  expect_var "app_port" "$INV3" "prod-db1"  "app_port: 5432" "$H"
  fi
else
  bad "ex3/inventory.yml 解析失败（最常见：缩进不对齐、主机名后面忘了冒号）"
fi
finish_ex "练习 3"

# ------------------------------------------------------------
if [ "$TOTAL_FAIL" -eq 0 ]; then
  echo "🎉 3 道题全部通过。去 git add / commit / push。"
  exit 0
else
  echo "还有 $TOTAL_FAIL 道题没过。按 ✗ 后面的提示一个个改。"
  exit 1
fi
