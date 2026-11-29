#!/usr/bin/env bash
# Day 01 · Linux 第 1 课 · 自动检查
# 用法（在本目录下）：  bash check.sh
#   - 在 macOS 上运行：会自动启动 ubuntu:24.04 容器，在容器里检查。
#   - 在容器里运行：直接检查。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

# ---------- 第 0 步：不在 Linux 上就转进容器（这一段要兼容 macOS 自带的 bash 3.2） ----------
if [[ "$(uname -s)" != "Linux" ]]; then
  if ! command -v docker >/dev/null 2>&1; then
    echo "✗ 没找到 docker 命令。先安装二选一：" >&2
    echo "    brew install --cask orbstack" >&2
    echo "    brew install --cask docker-desktop" >&2
    exit 1
  fi
  if ! docker info >/dev/null 2>&1; then
    echo "✗ docker 已安装但引擎没在运行：先打开 OrbStack 或 Docker Desktop，再重新运行。" >&2
    exit 1
  fi
  echo "→ 检测到 $(uname -s)，自动在 ubuntu:24.04 容器里运行检查……"
  exec docker run --rm -v "$SCRIPT_DIR":/work -w /work ubuntu:24.04 bash ./check.sh
fi

for tool in realpath readlink diff mktemp; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "✗ 缺少工具 $tool（ubuntu:24.04 默认自带，你是不是换了镜像？）" >&2
    exit 1
  fi
done

# ---------- 工具函数 ----------
PASS=0
FAIL=0
TOTAL=5
TMP_ROOT=""

cleanup() {
  if [[ -n "$TMP_ROOT" && -d "$TMP_ROOT" ]]; then
    rm -rf -- "$TMP_ROOT"
  fi
}
trap cleanup EXIT

pass() {
  printf '✓ %s\n' "$1"
  PASS=$((PASS + 1))
}

# fail <标题> [原因行...]
fail() {
  local title="$1"
  shift
  printf '✗ %s\n' "$title"
  local line
  for line in "$@"; do
    printf '%s\n' "$line" | sed 's/^/    /'
  done
  FAIL=$((FAIL + 1))
}

# 只保留「代码行」：去掉整行注释、行尾注释、空行
code_lines() {
  sed -e 's/^[[:space:]]*#.*$//' -e 's/[[:space:]]#.*$//' -- "$1" | grep -v '^[[:space:]]*$' || true
}

not_done() {
  grep -q 'I AM NOT DONE' -- "$1"
}

# 读取 key=value 文件里某个 key 的值（去掉首尾空格）
get_value() {
  local file="$1" key="$2"
  { grep -E "^[[:space:]]*${key}[[:space:]]*=" -- "$file" || true; } \
    | head -n 1 \
    | sed -E -e "s/^[[:space:]]*${key}[[:space:]]*=//" -e 's/^[[:space:]]+//' -e 's/[[:space:]]+$//'
}

# show_diff <期望> <实际>
show_diff() {
  diff <(printf '%s\n' "$1") <(printf '%s\n' "$2") | sed 's/^/  /' || true
}

# ---------- ex01 ----------
check_ex01() {
  local f="ex01_fhs.txt" title="ex01 目录地图（FHS）"
  if not_done "$f"; then fail "$title" "还没做：删掉文件里的 'I AM NOT DONE' 再来。"; return; fi

  local -a keys=(config logs user_homes root_home user_programs admin_programs temp devices process_info third_party_software)
  local -A want=(
    [config]=/etc [logs]=/var/log [user_homes]=/home [root_home]=/root
    [user_programs]=/usr/bin [admin_programs]=/usr/sbin [temp]=/tmp
    [devices]=/dev [process_info]=/proc [third_party_software]=/opt
  )
  local -a errors=()
  local key val
  for key in "${keys[@]}"; do
    val="$(get_value "$f" "$key")"
    # 允许末尾多一个 /（/etc/ 等价于 /etc），但 "/" 本身不处理
    if [[ "$val" != "/" ]]; then val="${val%/}"; fi
    if [[ -z "$val" ]]; then
      errors+=("$key：还是空的")
    elif [[ "$val" != /* ]]; then
      errors+=("$key：'$val' 不是绝对路径（要以 / 开头）")
    elif [[ ! -d "$val" ]]; then
      errors+=("$key：'$val' 在这个系统上根本不存在 —— 进容器 ls 看看")
    elif [[ "$val" != "${want[$key]}" ]]; then
      errors+=("$key：'$val' 不对，回 README 第 1 节再看一遍目录地图")
    fi
  done
  if ((${#errors[@]} == 0)); then pass "$title"; else fail "$title" "${errors[@]}"; fi
}

# ---------- ex02 ----------
check_ex02() {
  local f="ex02_navigate.sh" title="ex02 cd / pwd 走一圈"
  if not_done "$f"; then fail "$title" "还没做：删掉文件里的 'I AM NOT DONE' 再来。"; return; fi

  local code
  code="$(code_lines "$f")"
  local -a errors=()
  if ! bash -n "$f" 2>/dev/null; then
    fail "$title" "语法错误：运行 bash -n $f 看具体哪一行"
    return
  fi
  grep -qE '(^|[^[:alnum:]_])echo([^[:alnum:]_]|$)' <<<"$code" && errors+=("禁止用 echo 打印路径")
  grep -qE '^[[:space:]]*cd[[:space:]]+/var/log/?[[:space:]]*$' <<<"$code" || errors+=("TODO 1 要求用绝对路径 cd 到 /var/log（这一行应该以 cd / 开头）")
  grep -qE '^[[:space:]]*cd[[:space:]]+var/log' <<<"$code" && errors+=("TODO 1 那行相对路径 cd var/log 还没改")
  grep -q '/var/lib' <<<"$code" && errors+=("TODO 2 必须用相对路径，代码里不能出现 /var/lib")
  grep -q '/root' <<<"$code" && errors+=("TODO 3 必须用 ~，不能写死 /root")
  grep -qE '^[[:space:]]*cd[[:space:]]+-[[:space:]]*$' <<<"$code" || errors+=("TODO 4 必须用 cd -")

  local out rc=0
  out="$(cd / && bash "$SCRIPT_DIR/$f" 2>&1)" || rc=$?
  local expected
  expected="$(printf '%s\n' /var/log /var/lib "$HOME" /var/lib /)"
  if ((rc != 0)); then
    errors+=("脚本运行失败（退出码 $rc），输出：" "$out")
  elif [[ "$out" != "$expected" ]]; then
    errors+=("输出不对（< 期望  > 你的）：" "$(show_diff "$expected" "$out")")
  fi
  if ((${#errors[@]} == 0)); then pass "$title"; else fail "$title" "${errors[@]}"; fi
}

# ---------- ex03 ----------
check_ex03() {
  local f="ex03_relative.txt" title="ex03 手算相对路径"
  if not_done "$f"; then fail "$title" "还没做：删掉文件里的 'I AM NOT DONE' 再来。"; return; fi

  local -a from=(/var/log/nginx /home/deploy /etc/nginx/sites-enabled /srv/app/releases/v2 /usr/local/bin /opt/app)
  local -a to=(/var/log /home/deploy/.ssh /etc/nginx/sites-available /srv/app/shared/config /usr/bin /opt/app)
  local -a errors=()
  local i ans got
  for i in "${!from[@]}"; do
    ans="$(get_value "$f" "q$((i + 1))")"
    if [[ -z "$ans" ]]; then
      errors+=("q$((i + 1))：还是空的")
    elif [[ "$ans" == /* || "$ans" == "~"* ]]; then
      errors+=("q$((i + 1))：'$ans' 不是相对路径（不能以 / 或 ~ 开头）")
    else
      # -m：路径不存在也能算；-s：按字面处理 ..，不去解析真实的符号链接
      got="$(realpath -m -s -- "${from[$i]}/$ans")"
      if [[ "$got" != "${to[$i]}" ]]; then
        errors+=("q$((i + 1))：从 ${from[$i]} 执行 cd $ans 会到 $got，不是目标 ${to[$i]}")
      fi
    fi
  done
  if ((${#errors[@]} == 0)); then pass "$title"; else fail "$title" "${errors[@]}"; fi
}

# ---------- ex04 ----------
check_ex04() {
  local f="ex04_where.sh" title="ex04 程序在哪 / 符号链接 / 隐藏文件"
  if not_done "$f"; then fail "$title" "还没做：删掉文件里的 'I AM NOT DONE' 再来。"; return; fi
  if ! bash -n "$f" 2>/dev/null; then
    fail "$title" "语法错误：运行 bash -n $f 看具体哪一行"
    return
  fi

  local code
  code="$(code_lines "$f")"
  local -a errors=()
  grep -qE '(^|[^[:alnum:]_])echo([^[:alnum:]_]|$)' <<<"$code" && errors+=("禁止用 echo 打印答案")
  grep -q '/usr' <<<"$code" && errors+=("代码里出现了 /usr —— 答案要让命令查出来，不准写死")
  grep -qE 'ls[[:space:]]+(-[[:alnum:]]*a|.*[[:space:]]-[[:alnum:]]*a)' <<<"$code" \
    && errors+=("TODO 3 用了 ls -a（会把 . 和 .. 也列出来），换成另一个选项")

  local expected
  expected="$(
    command -v ls
    readlink -f /bin
    ls -A /etc/skel
    printf '%s\n' /bin
    cd /bin && pwd -P
  )"
  local out rc=0
  out="$(cd / && bash "$SCRIPT_DIR/$f" 2>&1)" || rc=$?
  if ((rc != 0)); then
    errors+=("脚本运行失败（退出码 $rc），输出：" "$out")
  elif [[ "$out" != "$expected" ]]; then
    errors+=("输出不对（< 期望  > 你的）：" "$(show_diff "$expected" "$out")")
  fi
  if ((${#errors[@]} == 0)); then pass "$title"; else fail "$title" "${errors[@]}"; fi
}

# ---------- ex05 ----------
check_ex05() {
  local f="ex05_rescue.sh" title="ex05 小实战：on-call 找日志和配置"
  if not_done "$f"; then fail "$title" "还没做：删掉文件里的 'I AM NOT DONE' 再来。"; return; fi
  if ! bash -n "$f" 2>/dev/null; then
    fail "$title" "语法错误：运行 bash -n $f 看具体哪一行"
    return
  fi

  local code
  code="$(code_lines "$f")"
  local -a errors=()
  local root_count
  root_count="$(grep -c 'DRILL_ROOT' <<<"$code" || true)"
  ((root_count == 1)) || errors+=("DRILL_ROOT 只能出现在起点那一行（现在出现了 $root_count 次），后面全部用相对路径")
  grep -qE '^[[:space:]]*cd[[:space:]]+["'\'']?[/~]' <<<"$code" && errors+=("后面的 cd 只能用相对路径，不能以 / 或 ~ 开头")
  grep -qE '(^|[^[:alnum:]_])echo([^[:alnum:]_]|$)' <<<"$code" && errors+=("禁止用 echo")

  # 搭模拟服务器（用 realpath 拿到不含符号链接的真实路径，保证 pwd 输出可比较）
  TMP_ROOT="$(realpath "$(mktemp -d)")"
  local R="$TMP_ROOT"
  mkdir -p "$R/etc/myapp" "$R/opt/myapp/bin" "$R/var/log/myapp"
  printf 'listen=8080\nlog_dir=/var/log/myapp\n' >"$R/etc/myapp/app.conf"
  printf '#!/bin/sh\necho myapp\n' >"$R/opt/myapp/bin/myapp"
  printf '2026-11-29T02:13:07Z ERROR db timeout\n' >"$R/var/log/myapp/app.log"
  printf '2026-11-28T23:59:59Z INFO rotated\n' >"$R/var/log/myapp/app.log.1"

  local expected
  expected="$(printf '%s\n' "$R/var/log/myapp" "$R/etc/myapp" "$R/var/log/myapp" app.log app.log.1 "$R/etc/myapp/app.conf")"
  local out rc=0
  out="$(cd / && DRILL_ROOT="$R" bash "$SCRIPT_DIR/$f" 2>&1)" || rc=$?
  if ((rc != 0)); then
    errors+=("脚本运行失败（退出码 $rc），输出：" "$out")
  elif [[ "$out" != "$expected" ]]; then
    errors+=("输出不对（< 期望  > 你的；路径里的临时目录是 $R）：" "$(show_diff "$expected" "$out")")
  fi
  if ((${#errors[@]} == 0)); then pass "$title"; else fail "$title" "${errors[@]}"; fi
}

echo "===== Day 01 · Linux 第 1 课 · 文件系统层级与导航 ====="
check_ex01
check_ex02
check_ex03
check_ex04
check_ex05
echo "-------------------------------------------------------"
echo "通过 $PASS/$TOTAL"
if ((FAIL > 0)); then
  echo "没全过。按 ✗ 下面的原因逐个修，修完重新跑 bash check.sh。"
  exit 1
fi
echo "全部通过。去提交：git add . && git commit -m \"day01 linux filesystem\" && git push"
