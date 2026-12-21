#!/usr/bin/env bash
# Day 17 检查器
# 用法：在 day17-ansible-first-playbook 目录里运行  ./check.sh
# 注意：它会删掉并重建 day17-web 容器，从干净环境判分（大约 1–3 分钟）。
#       检查完容器会留着，方便你进去看；不用了就 ./lab.sh down
set -euo pipefail

cd "$(dirname "$0")"

NAME="day17-web"
# 固定使用本目录的 ansible.cfg；关掉颜色，方便解析输出
export ANSIBLE_CONFIG="$PWD/ansible.cfg"
export ANSIBLE_NOCOLOR=1
export ANSIBLE_FORCE_COLOR=0

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

# ---------- 工具检查 ----------
need() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "✗ 缺少 $1，请先安装：$2" >&2
    exit 1
  fi
}
need docker "brew install --cask docker （装完打开 Docker Desktop）"
need ansible-playbook "brew install ansible"
if ! docker info >/dev/null 2>&1; then
  echo "✗ Docker 没在运行：先打开 Docker Desktop，等它显示 running 再试" >&2
  exit 1
fi
if ! ansible-doc -t connection community.docker.docker >/dev/null 2>&1; then
  echo "✗ 缺少 community.docker 集合，请运行：ansible-galaxy collection install community.docker" >&2
  exit 1
fi

# ---------- 小工具函数 ----------
in_box() { docker exec "$NAME" "$@"; }

# 输出目标路径的权限数字（如 755）；不存在则输出空字符串
perm_of() { in_box stat -c '%a' "$1" 2>/dev/null || true; }

say_fail() { printf '    ✗ %s\n' "$1"; }

# 静态规则：mode 必须带引号；模块必须写完整名；本课不许用 shell/command
static_check() {
  local pb="$1" bad=0 hits
  hits="$(grep -nE '^[[:space:]]*mode:[[:space:]]*[0-9]' "$pb" || true)"
  if [ -n "$hits" ]; then
    say_fail "第 $(printf '%s\n' "$hits" | cut -d: -f1 | tr '\n' ' ')行：mode 没加引号。改成 mode: \"0644\" 这种带引号的 4 位写法（README「mode 的坑」）"
    bad=1
  fi
  hits="$(grep -nE '^[[:space:]]*(-[[:space:]]+)?(package|apt|copy|file):' "$pb" || true)"
  if [ -n "$hits" ]; then
    say_fail "第 $(printf '%s\n' "$hits" | cut -d: -f1 | tr '\n' ' ')行：模块用了短名，要写完整名，例如 ansible.builtin.copy"
    bad=1
  fi
  hits="$(grep -nE '^[[:space:]]*(-[[:space:]]+)?(ansible\.builtin\.)?(shell|command|raw):' "$pb" || true)"
  if [ -n "$hits" ]; then
    say_fail "第 $(printf '%s\n' "$hits" | cut -d: -f1 | tr '\n' ' ')行：本课只许用 package/copy/file 模块，不要用 shell/command（不幂等，第 4 课详讲）"
    bad=1
  fi
  return "$bad"
}

syntax_ok() {
  local pb="$1" log="$TMP_DIR/$1.syntax"
  if ansible-playbook --syntax-check "$pb" >"$log" 2>&1; then
    return 0
  fi
  say_fail "语法检查没过（自己跑：ansible-playbook --syntax-check $pb），报错末尾："
  tail -n 8 "$log" | sed 's/^/        /'
  return 1
}

# 运行一次 playbook；失败时打印关键报错
run_pb() {
  local pb="$1" log="$2"
  if ansible-playbook "$pb" >"$log" 2>&1; then
    return 0
  fi
  say_fail "运行失败（自己跑：ansible-playbook $pb），关键报错："
  grep -E 'ERROR|fatal:|"msg"' "$log" >"$log.err" || true
  if [ -s "$log.err" ]; then
    head -n 6 "$log.err" | cut -c1-300 | sed 's/^/        /'
  else
    tail -n 8 "$log" | sed 's/^/        /'
  fi
  return 1
}

# 第二次运行必须 changed=0
idempotent() {
  local pb="$1" log="$TMP_DIR/$1.run2" changed
  run_pb "$pb" "$log" || return 1
  changed="$(grep -Eo 'changed=[0-9]+' "$log" | head -n 1 | cut -d= -f2 || true)"
  if [ "$changed" != "0" ]; then
    say_fail "第二次运行 changed=${changed:-?}（应为 0），说明不幂等。第二次仍然 changed 的 task："
    awk '/^TASK \[/{t=$0} /^changed:/{print "        " t}' "$log"
    return 1
  fi
  return 0
}

# 期望 $1 的权限是 $2
expect_perm() {
  local path="$1" want="$2" got
  got="$(perm_of "$path")"
  if [ -z "$got" ]; then
    say_fail "$path 不存在"
    return 1
  fi
  if [ "$got" != "$want" ]; then
    say_fail "$path 的实际权限是 $got，要求 $want（检查有没有写 mode，是否写成带引号的 \"0$want\"）"
    return 1
  fi
  return 0
}

# ---------- 练习 1 ----------
check_ex1() {
  local pb="ex1_fill.yml" bad=0 content lines
  static_check "$pb" || bad=1
  syntax_ok "$pb" || return 1
  run_pb "$pb" "$TMP_DIR/$pb.run1" || return 1

  if ! in_box sh -c 'command -v tree' >/dev/null 2>&1; then
    say_fail "tree 没装上：TODO 2 的 state 应为 present"
    bad=1
  fi
  if ! in_box test -d /opt/drills; then
    say_fail "/opt/drills 不是目录：TODO 3 的 state 应为 directory"
    bad=1
  else
    expect_perm /opt/drills 755 || bad=1
  fi
  content="$(in_box cat /etc/motd 2>/dev/null || true)"
  if [ "$content" != "Managed by Ansible - Day17" ]; then
    say_fail "/etc/motd 内容是「$content」，要求恰好是「Managed by Ansible - Day17」（检查 TODO 5 的 content 拼写和空格）"
    bad=1
  else
    lines="$(in_box sh -c 'wc -l < /etc/motd' | tr -d ' ')"
    if [ "$lines" != "1" ]; then
      say_fail "/etc/motd 末尾没有换行符：TODO 5 的 content 用双引号包住，末尾加 \\n"
      bad=1
    fi
    expect_perm /etc/motd 644 || bad=1
  fi
  idempotent "$pb" || bad=1
  return "$bad"
}

# ---------- 练习 2 ----------
check_ex2() {
  local pb="ex2_fix.yml" bad=0 got want secrets
  static_check "$pb" || bad=1
  syntax_ok "$pb" || return 1
  run_pb "$pb" "$TMP_DIR/$pb.run1" || return 1

  if ! in_box sh -c 'command -v jq' >/dev/null 2>&1; then
    say_fail "jq 没装上（错误 1 附近）"
    bad=1
  fi
  if ! in_box test -d /etc/day17; then
    say_fail "/etc/day17 不是目录（错误 2 附近）"
    bad=1
  else
    expect_perm /etc/day17 755 || bad=1
  fi
  got="$(in_box cat /etc/day17/app.conf 2>/dev/null || true)"
  want="$(cat files/app.conf)"
  if [ "$got" != "$want" ]; then
    say_fail "/etc/day17/app.conf 不存在或内容和 files/app.conf 不一致（错误 3 附近）"
    bad=1
  else
    expect_perm /etc/day17/app.conf 644 || bad=1
  fi
  secrets="$(perm_of /etc/day17/secrets)"
  if [ "$secrets" = "1274" ]; then
    say_fail "/etc/day17/secrets 实际权限是 1274：mode: 700 被 YAML 当成十进制 700 = 八进制 1274。改成 mode: \"0700\"（错误 4）"
    bad=1
  else
    expect_perm /etc/day17/secrets 700 || bad=1
  fi
  idempotent "$pb" || bad=1
  return "$bad"
}

# ---------- 练习 3 ----------
check_ex3() {
  local pb="ex3_site.yml" bad=0 target page
  static_check "$pb" || bad=1
  syntax_ok "$pb" || return 1
  run_pb "$pb" "$TMP_DIR/$pb.run1" || return 1

  if ! in_box sh -c 'command -v nginx' >/dev/null 2>&1; then
    say_fail "nginx 没装上（需求 1）"
    bad=1
  fi
  if in_box test -d /var/www/day17; then
    expect_perm /var/www/day17 755 || bad=1
  else
    say_fail "/var/www/day17 不是目录（需求 2：state 应为 directory）"
    bad=1
  fi
  expect_perm /var/www/day17/index.html 644 || bad=1
  expect_perm /etc/nginx/sites-available/day17.conf 644 || bad=1

  target="$(in_box readlink /etc/nginx/sites-enabled/day17.conf 2>/dev/null || true)"
  if [ "$target" != "/etc/nginx/sites-available/day17.conf" ]; then
    if in_box test -f /etc/nginx/sites-enabled/day17.conf; then
      say_fail "sites-enabled/day17.conf 是普通文件不是软链接（需求 5：file 模块 state 应为 link）"
    else
      say_fail "sites-enabled/day17.conf 没有指向 /etc/nginx/sites-available/day17.conf（需求 5：path 是链接本身，src 是它指向的目标）"
    fi
    bad=1
  fi
  if in_box test -e /etc/nginx/sites-enabled/default; then
    say_fail "/etc/nginx/sites-enabled/default 还在（需求 6：state 应为 absent）"
    bad=1
  fi

  if ! in_box nginx -t >"$TMP_DIR/nginx-t.log" 2>&1; then
    say_fail "容器里 nginx -t 没通过："
    tail -n 3 "$TMP_DIR/nginx-t.log" | sed 's/^/        /'
    bad=1
  else
    # 启动 nginx（容器里没有 systemd，直接运行 nginx 即后台启动），再用 python3 访问首页
    # 容器是刚重建的，nginx 一定没在跑；启动失败会在下面的访问检查里体现
    in_box nginx >/dev/null 2>&1 || true
    page="$(in_box python3 -c 'import urllib.request; print(urllib.request.urlopen("http://localhost/").read().decode())' 2>/dev/null || true)"
    if ! printf '%s' "$page" | grep -q 'Deployed by Ansible - Day17'; then
      say_fail "访问 http://localhost 没看到 index.html 的内容（检查需求 2–4 的路径）"
      bad=1
    fi
  fi
  idempotent "$pb" || bad=1
  return "$bad"
}

# ---------- 主流程 ----------
echo "== 准备干净的 $NAME 容器 =="
bash ./lab.sh up

passed=0
report() {
  if [ "$2" -eq 0 ]; then
    echo "  ✓ 练习 $1 通过"
    passed=$((passed + 1))
  else
    echo "  ✗ 练习 $1 未通过（按上面的提示改）"
  fi
}

echo
echo "== 练习 1 =="
rc=0; check_ex1 || rc=$?; report 1 "$rc"
echo
echo "== 练习 2 =="
rc=0; check_ex2 || rc=$?; report 2 "$rc"
echo
echo "== 练习 3 =="
rc=0; check_ex3 || rc=$?; report 3 "$rc"

echo
echo "== 结果：$passed/3 通过 =="
if [ "$passed" -eq 3 ]; then
  echo "全部通过。git add / commit / push 收工。"
  exit 0
fi
exit 1
