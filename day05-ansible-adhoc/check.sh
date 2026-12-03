#!/usr/bin/env bash
# Day 5 自动检查脚本
# 用法：
#   ./check.sh        检查全部 3 题
#   ./check.sh 2      只检查第 2 题（第 2、3 题会先确认第 1 题已通过）
#
# 兼容 macOS 自带的 bash 3.2：不用关联数组、不用 mapfile、不用 ${var,,}。

set -euo pipefail

cd "$(dirname "$0")"
LESSON_DIR="$(pwd)"
OUT_ROOT="${LESSON_DIR}/out"
LOG_DIR="${OUT_ROOT}/.check"

# 统一 Ansible 行为，让输出稳定、可 grep：
#   - 关闭颜色
#   - inventory 写错时直接报错，而不是 WARNING 后当成空清单继续跑
export ANSIBLE_NOCOLOR=1
export ANSIBLE_FORCE_COLOR=0
export ANSIBLE_INVENTORY_UNPARSED_FAILED=True
export ANSIBLE_LOCALHOST_WARNING=False
export ANSIBLE_DEPRECATION_WARNINGS=False
export ANSIBLE_RETRY_FILES_ENABLED=False

PASSED=0
FAILED=0

ok()   { printf '  \033[32m✓\033[0m %s\n' "$1"; }
bad()  { printf '  \033[31m✗\033[0m %s\n' "$1"; }
info() { printf '    %s\n' "$1"; }

# 打印某个日志文件的最后几行，帮助定位失败原因
show_tail() {
  local file="$1"
  if [[ -s "$file" ]]; then
    info "---- 输出最后 15 行（完整日志：${file#"${LESSON_DIR}"/}）----"
    tail -n 15 "$file" | sed 's/^/    | /'
  fi
}

# 跨平台取文件权限（Linux: stat -c，macOS: stat -f）
file_mode() {
  if stat -c '%a' "$1" >/dev/null 2>&1; then
    stat -c '%a' "$1"
  else
    stat -f '%Lp' "$1"
  fi
}

# 检查脚本里每一个 -m 后面的模块名都是 ansible.builtin.xxx（忽略注释行）
check_fqcn() {
  local file="$1" mods m
  mods="$(grep -v '^[[:space:]]*#' "$file" \
    | grep -oE -- '(-m|--module-name)[[:space:]]+[^[:space:];|&]+' \
    | awk '{print $2}' | tr -d "\"'" || true)"
  if [[ -z "$mods" ]]; then
    bad "没有找到任何 -m <模块>，你还没开始写？"
    return 1
  fi
  for m in $mods; do
    case "$m" in
      ansible.builtin.*) ;;
      *)
        bad "模块名必须写 FQCN（如 ansible.builtin.ping），发现：$m"
        return 1
        ;;
    esac
  done
  return 0
}

# 公共的 shell 质量检查：bash -n + shellcheck
check_shell_quality() {
  local file="$1"
  if ! bash -n "$file" 2>"${LOG_DIR}/bashn.log"; then
    bad "$file 有语法错误（bash -n）"
    show_tail "${LOG_DIR}/bashn.log"
    return 1
  fi
  ok "$file 语法正确（bash -n）"

  if ! shellcheck -x "$file" >"${LOG_DIR}/shellcheck.log" 2>&1; then
    bad "$file 未通过 shellcheck"
    show_tail "${LOG_DIR}/shellcheck.log"
    return 1
  fi
  ok "$file shellcheck 零警告"

  if ! grep -qE '^set -euo pipefail' "$file"; then
    bad "$file 缺少 set -euo pipefail"
    return 1
  fi
  return 0
}

require_tools() {
  local missing=0
  if ! command -v ansible >/dev/null 2>&1 || ! command -v ansible-inventory >/dev/null 2>&1; then
    printf '缺少 ansible。安装：brew install ansible\n' >&2
    missing=1
  fi
  if ! command -v shellcheck >/dev/null 2>&1; then
    printf '缺少 shellcheck。安装：brew install shellcheck\n' >&2
    missing=1
  fi
  if [[ "$missing" -ne 0 ]]; then
    exit 1
  fi
}

# ---------------------------------------------------------------- 练习 1
check_ex1() {
  local inv="ex1_inventory.ini" log="${LOG_DIR}/ex1.log" n

  if ! ansible-inventory -i "$inv" --graph >"$log" 2>&1; then
    bad "ansible-inventory 解析 $inv 失败"
    show_tail "$log"
    return 1
  fi
  ok "inventory 能被正确解析"

  # local 组：只有 localhost
  if ! ansible local -i "$inv" --list-hosts >"$log" 2>&1; then
    bad "找不到组 local"
    show_tail "$log"
    return 1
  fi
  if ! grep -qE '^[[:space:]]+localhost$' "$log" || ! grep -q 'hosts (1)' "$log"; then
    bad "local 组应当只有 1 台主机 localhost"
    show_tail "$log"
    return 1
  fi
  ok "local 组 = [localhost]"

  # web 组：只有 web1
  if ! ansible web -i "$inv" --list-hosts >"$log" 2>&1; then
    bad "找不到组 web"
    show_tail "$log"
    return 1
  fi
  if ! grep -qE '^[[:space:]]+web1$' "$log" || ! grep -q 'hosts (1)' "$log"; then
    bad "web 组应当只有 1 台主机 web1"
    show_tail "$log"
    return 1
  fi
  ok "web 组 = [web1]"

  # 主机变量
  ansible-inventory -i "$inv" --host web1 >"$log" 2>&1 || true
  if ! grep -qE '"ansible_host":[[:space:]]*"127\.0\.0\.1"' "$log"; then
    bad "web1 的 ansible_host 应为 127.0.0.1"
    show_tail "$log"
    return 1
  fi
  ok "web1 → ansible_host=127.0.0.1"

  for h in localhost web1; do
    ansible-inventory -i "$inv" --host "$h" >"$log" 2>&1 || true
    if ! grep -qE '"ansible_connection":[[:space:]]*"local"' "$log"; then
      bad "$h 没有设置 ansible_connection=local"
      return 1
    fi
    if ! grep -q 'ansible_python_interpreter' "$log"; then
      bad "$h 没有设置 ansible_python_interpreter"
      return 1
    fi
  done
  ok "两台主机都是本地连接，并指定了 Python 解释器"

  # 真正连一次
  if ! ansible all -i "$inv" -m ansible.builtin.ping -o >"$log" 2>&1; then
    bad "ansible all -m ansible.builtin.ping 失败"
    show_tail "$log"
    return 1
  fi
  n="$(grep -c ' | SUCCESS' "$log" || true)"
  if [[ "$n" -ne 2 ]]; then
    bad "ping 应当有 2 台 SUCCESS，实际 $n 台"
    show_tail "$log"
    return 1
  fi
  if grep -qi 'interpreter' "$log"; then
    bad "ping 输出里出现了 Python 解释器相关警告，检查 ansible_python_interpreter 写法"
    show_tail "$log"
    return 1
  fi
  ok "ping：2 台主机全部 pong"
  return 0
}

# ---------------------------------------------------------------- 练习 2
check_ex2() {
  local script="ex2_adhoc.sh" out_dir="${OUT_ROOT}/ex2"
  local log1="${LOG_DIR}/ex2.run1.log" log2="${LOG_DIR}/ex2.run2.log" n m

  check_shell_quality "$script" || return 1
  check_fqcn "$script" || return 1
  ok "所有模块都写了 FQCN"

  rm -rf "$out_dir"

  if ! bash "$script" >"$log1" 2>&1; then
    bad "第一次运行失败（退出码非 0）"
    show_tail "$log1"
    return 1
  fi
  ok "第一次运行成功"

  if ! grep -q '^localhost | SUCCESS' "$log1" || ! grep -q '^web1 | SUCCESS' "$log1"; then
    bad "第 1 步：没看到 localhost 和 web1 都 ping 成功"
    show_tail "$log1"
    return 1
  fi
  ok "第 1 步：all 组 ping 成功"

  if ! grep -q '^localhost | CHANGED | rc=0 >>' "$log1" || ! grep -qE '^(Darwin|Linux)$' "$log1"; then
    bad "第 2 步：没看到 localhost 上 uname -s 的执行结果（应为 Darwin 或 Linux）"
    show_tail "$log1"
    return 1
  fi
  ok "第 2 步：command 模块执行 uname -s"

  n="$(grep -c '^web1 |' "$log1" || true)"
  if [[ "$n" -ne 1 ]]; then
    bad "web1 应该只出现在第 1 步（ping），实际出现 $n 次——第 2~4 步要限定 local 组"
    show_tail "$log1"
    return 1
  fi
  ok "第 2~4 步只作用于 local 组"

  if [[ ! -d "$out_dir" ]]; then
    bad "第 3 步：目录 out/ex2 不存在"
    return 1
  fi
  m="$(file_mode "$out_dir")"
  if [[ "$m" != "755" ]]; then
    bad "第 3 步：out/ex2 权限应为 755，实际 $m"
    return 1
  fi
  ok "第 3 步：目录 out/ex2 存在，权限 755"

  if [[ ! -f "${out_dir}/hello.txt" ]]; then
    bad "第 4 步：out/ex2/hello.txt 不存在"
    return 1
  fi
  if [[ "$(cat "${out_dir}/hello.txt")" != "hello ansible" ]]; then
    bad "第 4 步：hello.txt 内容应为 'hello ansible'，实际：'$(cat "${out_dir}/hello.txt")'"
    return 1
  fi
  m="$(file_mode "${out_dir}/hello.txt")"
  if [[ "$m" != "644" ]]; then
    bad "第 4 步：hello.txt 权限应为 644，实际 $m"
    return 1
  fi
  ok "第 4 步：hello.txt 内容和权限正确"

  n="$(grep -c '^localhost | CHANGED' "$log1" || true)"
  if [[ "$n" -ne 3 ]]; then
    bad "第一次运行应有 3 个 CHANGED（command + file + copy 各一个），实际 $n 个——第 3、4 步要分别用 file 和 copy 模块各写一条"
    show_tail "$log1"
    return 1
  fi

  if ! bash "$script" >"$log2" 2>&1; then
    bad "第二次运行失败"
    show_tail "$log2"
    return 1
  fi
  n="$(grep -c '| CHANGED' "$log2" || true)"
  if [[ "$n" -ne 1 ]]; then
    bad "第二次运行应当只有 command 那 1 个 CHANGED，实际 $n 个——第 3、4 步不幂等（是不是用了 command/shell？）"
    show_tail "$log2"
    return 1
  fi
  ok "第二次运行：第 3、4 步均为 SUCCESS（幂等）"
  return 0
}

# ---------------------------------------------------------------- 练习 3
# 运行 ex3，返回退出码，不让 set -e 中断检查脚本
run_ex3() {
  local log="$1"
  shift
  local rc=0
  bash ex3_maintenance.sh "$@" >"$log" 2>"${log}.err" || rc=$?
  return "$rc"
}

check_ex3() {
  local script="ex3_maintenance.sh" www="${OUT_ROOT}/www"
  local page="${OUT_ROOT}/www/maintenance.html" log="${LOG_DIR}/ex3.log" rc m

  check_shell_quality "$script" || return 1
  check_fqcn "$script" || return 1
  if grep -v '^[[:space:]]*#' "$script" | grep -qE 'ansible\.builtin\.(command|shell|raw)'; then
    bad "本题不准用 command / shell / raw 模块"
    return 1
  fi
  ok "全部 FQCN，且没有用 command/shell/raw"

  # 参数校验
  rc=0; run_ex3 "$log" || rc=$?
  if [[ "$rc" -ne 2 ]] || ! grep -q '用法' "${log}.err"; then
    bad "不带参数时应往标准错误打印含「用法」的说明并 exit 2（实际退出码 $rc）"
    show_tail "${log}.err"
    return 1
  fi
  rc=0; run_ex3 "$log" restart || rc=$?
  if [[ "$rc" -ne 2 ]] || ! grep -q '用法' "${log}.err"; then
    bad "参数为 restart 时应往标准错误打印含「用法」的说明并 exit 2（实际退出码 $rc）"
    show_tail "${log}.err"
    return 1
  fi
  rc=0; run_ex3 "$log" on off || rc=$?
  if [[ "$rc" -ne 2 ]]; then
    bad "传 2 个参数时应 exit 2（实际退出码 $rc）"
    return 1
  fi
  ok "参数校验：缺参数 / 非法参数 / 多参数 都 exit 2 并打印用法"

  rm -rf "$www"

  # on 第一次
  rc=0; run_ex3 "$log" on || rc=$?
  if [[ "$rc" -ne 0 ]]; then
    bad "on 运行失败（退出码 $rc）"
    show_tail "$log"; show_tail "${log}.err"
    return 1
  fi
  if grep -q '^localhost |' "$log"; then
    bad "on 的输出里出现了 localhost——只能作用于 web 组"
    show_tail "$log"
    return 1
  fi
  if ! grep -q '^web1 | SUCCESS' "$log"; then
    bad "on 的输出里没看到 web1 的 ping SUCCESS（先检查再动手）"
    show_tail "$log"
    return 1
  fi
  ok "on：先 ping web 组，且只作用于 web1"

  if [[ ! -d "$www" ]] || [[ "$(file_mode "$www")" != "755" ]]; then
    bad "on 之后 out/www 应存在且权限为 755"
    return 1
  fi
  if [[ ! -f "$page" ]]; then
    bad "on 之后 out/www/maintenance.html 不存在"
    return 1
  fi
  if [[ "$(cat "$page")" != "<h1>Under maintenance</h1>" ]]; then
    bad "maintenance.html 内容不对，实际：'$(cat "$page")'"
    return 1
  fi
  m="$(file_mode "$page")"
  if [[ "$m" != "644" ]]; then
    bad "maintenance.html 权限应为 644，实际 $m"
    return 1
  fi
  ok "on：目录 755、页面内容正确、权限 644"

  # on 第二次：幂等
  rc=0; run_ex3 "$log" on || rc=$?
  if [[ "$rc" -ne 0 ]] || grep -q '| CHANGED' "$log"; then
    bad "第二次 on 不应出现 CHANGED（退出码 $rc）"
    show_tail "$log"
    return 1
  fi
  ok "on 连跑两次：第二次没有任何 CHANGED"

  # off 第一次
  rc=0; run_ex3 "$log" off || rc=$?
  if [[ "$rc" -ne 0 ]]; then
    bad "off 运行失败（退出码 $rc）"
    show_tail "$log"; show_tail "${log}.err"
    return 1
  fi
  if [[ -e "$page" ]]; then
    bad "off 之后 maintenance.html 应当被删除"
    return 1
  fi
  if [[ ! -d "$www" ]]; then
    bad "off 只删页面，out/www 目录应当保留"
    return 1
  fi
  if ! grep -q '^web1 | CHANGED' "$log"; then
    bad "第一次 off 应当报告 web1 CHANGED（文件被删了）"
    show_tail "$log"
    return 1
  fi
  ok "off：页面已删除，目录保留"

  # off 第二次：幂等
  rc=0; run_ex3 "$log" off || rc=$?
  if [[ "$rc" -ne 0 ]] || grep -q '| CHANGED' "$log"; then
    bad "第二次 off 应成功且不出现 CHANGED（退出码 $rc）"
    show_tail "$log"; show_tail "${log}.err"
    return 1
  fi
  ok "off 连跑两次：第二次没有任何 CHANGED"

  # 不可达时的处理：用一个指向不存在 Python 的临时 inventory 模拟 ping 失败
  local broken="${LOG_DIR}/broken_inventory.ini" tmp_script="${LOG_DIR}/ex3_broken.sh"
  printf '[web]\nweb1 ansible_host=127.0.0.1 ansible_connection=local ansible_python_interpreter=/nonexistent/python3\n' >"$broken"
  sed "s|^INVENTORY=.*|INVENTORY=\"${broken}\"|" "$script" >"$tmp_script"
  rc=0; bash "$tmp_script" on >"$log" 2>"${log}.err" || rc=$?
  if [[ "$rc" -ne 1 ]]; then
    bad "web 组 ping 失败时应 exit 1（实际退出码 $rc）"
    show_tail "${log}.err"
    return 1
  fi
  if [[ ! -s "${log}.err" ]]; then
    bad "ping 失败时应往标准错误打印说明"
    return 1
  fi
  # 临时脚本放在 LOG_DIR 里，它的 SCRIPT_DIR 也就是 LOG_DIR
  if [[ -e "${LOG_DIR}/out/www/maintenance.html" ]]; then
    bad "ping 失败后不应该继续创建页面"
    return 1
  fi
  rm -rf "${LOG_DIR}/out"
  ok "ping 失败：打印原因、exit 1、不再继续动手"
  return 0
}

# ---------------------------------------------------------------- 主流程
run_one() {
  local num="$1"
  printf '\n练习 %s\n' "$num"
  if "check_ex${num}"; then
    PASSED=$((PASSED + 1))
    printf '  → 练习 %s 通过\n' "$num"
  else
    FAILED=$((FAILED + 1))
    printf '  → 练习 %s 未通过\n' "$num"
  fi
}

main() {
  local target="${1:-all}"
  case "$target" in
    all|1|2|3) ;;
    *)
      printf '用法: %s [1|2|3]\n' "$0" >&2
      exit 2
      ;;
  esac

  require_tools
  mkdir -p "$LOG_DIR"
  printf 'ansible: %s\n' "$(ansible --version | head -n 1)"

  if [[ "$target" == "1" || "$target" == "all" ]]; then
    run_one 1
  fi

  if [[ "$target" == "2" || "$target" == "3" || "$target" == "all" ]]; then
    # 2、3 题依赖 ex1 的 inventory，先静默确认 ex1 可用
    if [[ "$target" != "all" ]] && ! check_ex1 >/dev/null 2>&1; then
      printf '\n练习 1 还没通过，练习 2、3 依赖它的 inventory。先运行 ./check.sh 1\n' >&2
      exit 1
    fi
    if [[ "$target" == "all" && "$FAILED" -gt 0 ]]; then
      printf '\n练习 1 未通过，跳过练习 2、3（它们依赖 ex1 的 inventory）\n'
      FAILED=$((FAILED + 2))
    else
      if [[ "$target" == "2" || "$target" == "all" ]]; then run_one 2; fi
      if [[ "$target" == "3" || "$target" == "all" ]]; then run_one 3; fi
    fi
  fi

  printf '\n结果：%d 通过，%d 未通过\n' "$PASSED" "$FAILED"
  if [[ "$FAILED" -gt 0 ]]; then
    exit 1
  fi
  printf '全部通过。现在可以打开 SOLUTION_做完再看.md 对答案了。\n'
}

main "$@"
