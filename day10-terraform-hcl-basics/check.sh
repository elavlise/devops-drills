#!/usr/bin/env bash
# Day 10 检查器 · Terraform 第 2 课 · HCL 语法与 resource
#
# 用法（在 day10-terraform-hcl-basics 目录里）：
#   ./check.sh        检查全部 3 道题
#   ./check.sh 2      只检查第 2 题
#
# 原理：把每道题的 *.tf 复制到一个临时目录，在那里真实执行
#   terraform init → validate → fmt -check → apply → 再 plan 一次（必须无变更）
# 然后检查生成的文件内容和权限。你的练习目录不会被弄脏，临时目录结束时自动删除。
# 需要联网：init 要从 Terraform Registry 下载 provider。

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PASS=0
FAIL=0
WORK_ROOT=""

# cleanup 由下面的 trap 间接调用，shellcheck 看不出来，所以关掉这一条提示
# shellcheck disable=SC2329
cleanup() {
  if [[ -n "$WORK_ROOT" && -d "$WORK_ROOT" ]]; then
    rm -rf "$WORK_ROOT"
  fi
}
trap cleanup EXIT

ok() {
  printf '  ✓ %s\n' "$1"
}

bad() {
  printf '  ✗ %s\n' "$1"
}

# 打印日志最后 20 行，帮助定位 terraform 的报错
show_log() {
  echo "    ---- terraform 输出（最后 20 行）----"
  tail -n 20 "$1" | sed 's/^/    /'
  echo "    ------------------------------------"
}

# 取文件权限的数字形式：GNU stat 用 -c，macOS 自带的 BSD stat 用 -f
perm_of() {
  stat -c '%a' "$1" 2>/dev/null || stat -f '%Lp' "$1"
}

# ---------- 工具检查 ----------
if ! command -v terraform >/dev/null 2>&1; then
  echo "✗ 没找到 terraform。安装："
  echo "    brew tap hashicorp/tap && brew install hashicorp/tap/terraform"
  exit 1
fi

# provider 缓存：三道题共用，少下载几次（已经设置过就沿用你的设置）
export TF_PLUGIN_CACHE_DIR="${TF_PLUGIN_CACHE_DIR:-$HOME/.terraform.d/plugin-cache}"
mkdir -p "$TF_PLUGIN_CACHE_DIR"
export TF_IN_AUTOMATION=1

WORK_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/day10-check.XXXXXX")"

# 通用流水线：复制 → init → validate → fmt -check → apply → 再 plan
# 参数：$1 = 题号，$2 = 练习目录名
# 成功返回 0，并把临时目录路径写进全局变量 W
W=""
run_pipeline() {
  local n="$1" ex="$2"
  local src="$SCRIPT_DIR/$ex"
  local log="$WORK_ROOT/ex$n.log"
  W="$WORK_ROOT/ex$n"

  if ! ls "$src"/*.tf >/dev/null 2>&1; then
    bad "练习 $n：$ex 里找不到 .tf 文件"
    return 1
  fi
  mkdir -p "$W"
  cp "$src"/*.tf "$W"/

  if ! terraform -chdir="$W" init -input=false -no-color >"$log" 2>&1; then
    bad "练习 $n：terraform init 失败。最常见原因是语法错误（看下面的文件名:行号），其次是没联网"
    show_log "$log"
    return 1
  fi

  if ! terraform -chdir="$W" validate -no-color >"$log" 2>&1; then
    bad "练习 $n：terraform validate 失败 —— 语法或类型不对，按下面报错里的行号去改"
    show_log "$log"
    return 1
  fi
  ok "练习 $n：init + validate 通过"

  if ! terraform fmt -check -diff -no-color "$src" >"$log" 2>&1; then
    bad "练习 $n：格式不规范。进入 $ex 目录运行 terraform fmt 自动修好（下面是差异）"
    show_log "$log"
    return 1
  fi
  ok "练习 $n：terraform fmt -check 通过"

  if ! terraform -chdir="$W" apply -auto-approve -input=false -no-color >"$log" 2>&1; then
    bad "练习 $n：terraform apply 失败，看下面的报错"
    show_log "$log"
    return 1
  fi
  ok "练习 $n：apply 成功"

  local rc=0
  terraform -chdir="$W" plan -detailed-exitcode -input=false -no-color >"$log" 2>&1 || rc=$?
  if [[ "$rc" -eq 2 ]]; then
    bad "练习 $n：apply 之后再 plan 还有变更 —— 配置不是稳定的，同一份代码每次跑结果都不一样"
    show_log "$log"
    return 1
  elif [[ "$rc" -ne 0 ]]; then
    bad "练习 $n：第二次 plan 出错"
    show_log "$log"
    return 1
  fi
  ok "练习 $n：第二次 plan 无变更（No changes）"
  return 0
}

# ---------- 练习 1 ----------
check_ex1() {
  echo "练习 1：ex1_fill（填空）"
  if ! run_pipeline 1 ex1_fill; then
    FAIL=$((FAIL + 1))
    return 0
  fi
  local ok_all=1

  if [[ ! -f "$W/hello.txt" ]]; then
    bad "练习 1：没生成 hello.txt —— 检查 TODO 2 的 filename，必须是 \"\${path.module}/hello.txt\""
    ok_all=0
  elif ! printf 'Hello, HCL!\n' | cmp -s - "$W/hello.txt"; then
    bad "练习 1：hello.txt 内容不对。要求正好是 Hello, HCL! 加一个换行（\\n），大小写、逗号、感叹号都要一致"
    ok_all=0
  else
    ok "练习 1：hello.txt 内容正确"
  fi

  if [[ -f "$W/hello.txt" ]]; then
    local p
    p="$(perm_of "$W/hello.txt")"
    if [[ "$p" != "644" ]]; then
      bad "练习 1：hello.txt 权限是 $p，要求 644 —— TODO 4 写 file_permission = \"0644\"（不写的话默认是 0777 再扣掉 umask）"
      ok_all=0
    else
      ok "练习 1：hello.txt 权限 644"
    fi
  fi

  if ! grep -q 'local_file\.hello\.content' "$SCRIPT_DIR/ex1_fill/main.tf"; then
    bad "练习 1：copy 资源的 content 没有引用 local_file.hello.content（TODO 5 不准把文字再抄一遍）"
    ok_all=0
  elif [[ ! -f "$W/copy.txt" ]] || ! cmp -s "$W/hello.txt" "$W/copy.txt"; then
    bad "练习 1：copy.txt 和 hello.txt 内容不一致"
    ok_all=0
  else
    ok "练习 1：copy.txt 通过引用得到相同内容"
  fi

  if [[ "$ok_all" -eq 1 ]]; then
    PASS=$((PASS + 1))
  else
    FAIL=$((FAIL + 1))
  fi
}

# ---------- 练习 2 ----------
check_ex2() {
  echo "练习 2：ex2_fix（改错）"
  if ! run_pipeline 2 ex2_fix; then
    FAIL=$((FAIL + 1))
    return 0
  fi
  local f="$W/inventory.txt" ok_all=1

  if [[ ! -f "$f" ]]; then
    bad "练习 2：没生成 inventory.txt —— 检查 filename"
    ok_all=0
  elif grep -q 'random_pet' "$f"; then
    bad "练习 2：inventory.txt 里写进去的是字面文字 \"$(head -n 1 "$f")\"。错误 4 没改好：引用要放进 \${ } 里才会被替换"
    ok_all=0
  elif [[ "$(wc -l <"$f" | tr -d ' ')" != "1" ]] || ! grep -Eq '^server=[a-z]+-[a-z]+$' "$f"; then
    bad "练习 2：inventory.txt 内容应该正好一行 server=形容词-名词（末尾带换行），实际是：$(head -n 1 "$f")"
    ok_all=0
  else
    ok "练习 2：inventory.txt 内容正确：$(head -n 1 "$f")"
  fi

  # 这里要找的就是字面的 ${...}（HCL 插值），故意用单引号不让 bash 展开
  # shellcheck disable=SC2016
  if ! grep -qF '${random_pet.server.id}' "$SCRIPT_DIR/ex2_fix/main.tf"; then
    bad "练习 2：main.tf 里找不到 \${random_pet.server.id} —— 名字必须来自 random_pet，不准写死"
    ok_all=0
  fi

  if [[ -f "$f" && "$(perm_of "$f")" != "644" ]]; then
    bad "练习 2：inventory.txt 权限不是 644 —— 不要删 file_permission 那一行"
    ok_all=0
  fi

  if [[ "$ok_all" -eq 1 ]]; then
    PASS=$((PASS + 1))
  else
    FAIL=$((FAIL + 1))
  fi
}

# ---------- 练习 3 ----------
check_ex3() {
  echo "练习 3：ex3_appconf（按骨架补全）"
  if ! run_pipeline 3 ex3_appconf; then
    FAIL=$((FAIL + 1))
    return 0
  fi
  local conf="$W/app.conf" rb="$W/RUNBOOK.txt" ok_all=1
  local port_conf="" port_rb=""

  if [[ ! -f "$conf" ]]; then
    bad "练习 3：没生成 app.conf —— 检查 app_conf 资源的 filename"
    ok_all=0
  else
    if [[ "$(wc -l <"$conf" | tr -d ' ')" != "3" ]]; then
      bad "练习 3：app.conf 应该正好 3 行，现在是 $(wc -l <"$conf" | tr -d ' ') 行。heredoc 里不要多写空行"
      ok_all=0
    fi
    if ! grep -Eq '^app_name=app-[a-z]+-[a-z]+$' "$conf"; then
      bad "练习 3：app.conf 缺少形如 app_name=app-brave-otter 的一行。检查 random_pet 的 length = 2 和 prefix = \"app\"，以及等号两边不要有空格、行首不要有缩进"
      ok_all=0
    fi
    if ! grep -Eq '^port=8[0-9][0-9][0-9]$' "$conf"; then
      bad "练习 3：app.conf 缺少形如 port=8xxx 的一行。检查 random_integer 的 min/max 和插值引用"
      ok_all=0
    else
      port_conf="$(grep '^port=' "$conf" | cut -d '=' -f 2)"
    fi
    if ! grep -qx 'env=dev' "$conf"; then
      bad "练习 3：app.conf 缺少 env=dev 这一行"
      ok_all=0
    fi
    if [[ "$(perm_of "$conf")" != "640" ]]; then
      bad "练习 3：app.conf 权限是 $(perm_of "$conf")，要求 640"
      ok_all=0
    fi
    if [[ "$ok_all" -eq 1 ]]; then
      ok "练习 3：app.conf 内容和权限正确"
    fi
  fi

  if [[ ! -f "$rb" ]]; then
    bad "练习 3：没生成 RUNBOOK.txt —— 注意文件名大小写"
    ok_all=0
  elif [[ "$(wc -l <"$rb" | tr -d ' ')" != "1" ]] || ! grep -Eq '^check: curl http://localhost:8[0-9][0-9][0-9]/health$' "$rb"; then
    bad "练习 3：RUNBOOK.txt 应该正好一行 check: curl http://localhost:<端口>/health（末尾带换行），实际是：$(head -n 1 "$rb")"
    ok_all=0
  else
    port_rb="$(cut -d ':' -f 4 "$rb" | cut -d '/' -f 1)"
    if [[ "$(perm_of "$rb")" != "644" ]]; then
      bad "练习 3：RUNBOOK.txt 权限是 $(perm_of "$rb")，要求 644"
      ok_all=0
    else
      ok "练习 3：RUNBOOK.txt 内容和权限正确"
    fi
  fi

  if [[ -n "$port_conf" && -n "$port_rb" && "$port_conf" != "$port_rb" ]]; then
    bad "练习 3：两个文件的端口不一致（app.conf=$port_conf，RUNBOOK=$port_rb）—— 两处都要引用同一个 random_integer"
    ok_all=0
  fi

  local refs
  # 没匹配时 grep 返回 1，在 pipefail 下会让整条命令失败；|| true 兜底，此时计数为 0
  refs="$(grep -Eo 'random_integer\.port\.(result|id)' "$SCRIPT_DIR/ex3_appconf/main.tf" | wc -l | tr -d ' ')" || true
  if [[ "$refs" -lt 2 ]]; then
    bad "练习 3：端口没有在两个文件里都引用 random_integer.port（找到 $refs 处）—— 不准写死数字"
    ok_all=0
  fi
  if ! grep -q '<<-EOT' "$SCRIPT_DIR/ex3_appconf/main.tf"; then
    bad "练习 3：app.conf 的 content 要用 heredoc（<<-EOT ... EOT）写"
    ok_all=0
  fi

  if [[ "$ok_all" -eq 1 ]]; then
    PASS=$((PASS + 1))
  else
    FAIL=$((FAIL + 1))
  fi
}

# ---------- 主流程 ----------
only="${1:-all}"
case "$only" in
  all)
    check_ex1
    echo
    check_ex2
    echo
    check_ex3
    ;;
  1) check_ex1 ;;
  2) check_ex2 ;;
  3) check_ex3 ;;
  *)
    echo "用法：./check.sh [1|2|3]" >&2
    exit 2
    ;;
esac

echo
echo "结果：通过 $PASS 题，未通过 $FAIL 题"
if [[ "$FAIL" -eq 0 ]]; then
  echo "全部通过。git add / commit / push，收工。"
  exit 0
fi
exit 1
