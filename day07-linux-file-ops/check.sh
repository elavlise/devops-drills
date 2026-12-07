#!/usr/bin/env bash
# Day 07 检查器：bash -n → shellcheck → 在 ubuntu:24.04 里真实运行 → 比对结果
# 用法：在本课目录里运行  bash check.sh
# 兼容 macOS 自带 bash 3.2。
#   macOS：练习脚本放进 Docker 的 ubuntu:24.04 里跑（保证 GNU 工具行为一致）
#   Linux：直接在本机跑
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$DIR"

IMAGE="ubuntu:24.04"
PASS=0
FAIL=0
TMPD="$(mktemp -d)"
trap 'rm -rf "$TMPD"' EXIT

red()   { printf '\033[31m%s\033[0m\n' "$*"; }
green() { printf '\033[32m%s\033[0m\n' "$*"; }
info()  { printf '    %s\n' "$*"; }

ok()   { green "  ✓ $*"; PASS=$((PASS + 1)); }
bad()  { red   "  ✗ $*"; FAIL=$((FAIL + 1)); }

# ---------- 工具检查 ----------
need_tools() {
  local missing=0
  if ! command -v shellcheck >/dev/null 2>&1; then
    red "缺少 shellcheck。安装：brew install shellcheck"
    missing=1
  fi
  if [ "$(uname -s)" != "Linux" ]; then
    if ! command -v docker >/dev/null 2>&1; then
      red "缺少 docker。安装 Docker Desktop：brew install --cask docker（装完打开一次 Docker.app）"
      missing=1
    elif ! docker info >/dev/null 2>&1; then
      red "Docker 没有在运行。先打开 Docker Desktop，等左下角变绿再重新运行 check.sh"
      missing=1
    fi
  fi
  if [ "$missing" -ne 0 ]; then
    exit 2
  fi
}

# ---------- 在 ubuntu 里运行一个练习，把结果分段打印 ----------
# shellcheck disable=SC2016
RUNNER='
script=$1
n=$2
o=$(mktemp)
e=$(mktemp)
rc=0
bash "$script" >"$o" 2>"$e" || rc=$?
echo "@@RC $rc"
echo "@@OUT"
cat "$o"
echo "@@ERR"
cat "$e"
echo "@@TREE"
if [ -d "/tmp/day07/ex$n" ]; then (cd "/tmp/day07/ex$n" && find . -mindepth 1 | LC_ALL=C sort); fi
echo "@@OLD"
if [ -d "/tmp/day07/ex$n/backup" ]; then (cd "/tmp/day07/ex$n" && find backup -type f -mtime +7 | LC_ALL=C sort); fi
echo "@@END"
'

run_exercise() {
  # $1=脚本文件名 $2=练习编号 ；结果写到 $TMPD/run$2.txt
  local script=$1 n=$2
  if [ "$(uname -s)" = "Linux" ]; then
    bash -c "$RUNNER" _ "$script" "$n" >"$TMPD/run$n.txt" 2>&1 || true
  else
    docker run --rm -v "$DIR":/work:ro -w /work "$IMAGE" \
      bash -c "$RUNNER" _ "$script" "$n" >"$TMPD/run$n.txt" 2>&1 || true
  fi
}

# 取出某一段：section 文件 段名
section() {
  awk -v want="@@$2" '
    /^@@/ { p = ($0 == want); next }
    p { print }
  ' "$1"
}

run_rc() {
  grep '^@@RC ' "$1" | cut -d' ' -f2
}

# 去掉注释行后的代码
code_of() {
  grep -v '^[[:space:]]*#' "$1" || true
}

# ---------- 静态检查：bash -n + shellcheck ----------
static_check() {
  local f=$1 label=$2
  if ! bash -n "$f" 2>"$TMPD/syntax.txt"; then
    bad "$label 语法错误（bash -n 失败），先修语法："
    sed 's/^/      /' "$TMPD/syntax.txt"
    return 1
  fi
  if ! shellcheck "$f" >"$TMPD/sc.txt" 2>&1; then
    bad "$label shellcheck 有警告（要求零警告）。按提示改，SC 编号可在 https://www.shellcheck.net/wiki/ 查："
    head -n 30 "$TMPD/sc.txt" | sed 's/^/      /'
    return 1
  fi
  ok "$label 语法检查 + shellcheck 零警告"
  return 0
}

show_diff() {
  # $1=期望 $2=实际
  info "期望（-）vs 你的结果（+）："
  diff -u "$1" "$2" | tail -n +3 | sed 's/^/      /' || true
}

# =====================================================================
check_ex1() {
  local f=ex1_build_layout.sh
  echo ""
  echo "【练习 1】$f"
  static_check "$f" "练习1" || return 0

  if code_of "$f" | grep -Eq 'mkdir[[:space:]]+-p[[:space:]].*\{[^}]*,[^}]*\}'; then
    ok "练习1 TODO1 用了 mkdir -p + 花括号"
  else
    bad "练习1 TODO1 要求【一条】mkdir -p 命令配合花括号 {…,…} 建出三个目录（见 README 第 2 节），例如 mkdir -p 父目录/{a,b}"
  fi

  run_exercise "$f" 1
  local rc
  rc="$(run_rc "$TMPD/run1.txt")"
  if [ "$rc" != "0" ]; then
    bad "练习1 脚本运行失败（退出码 $rc），错误信息："
    section "$TMPD/run1.txt" ERR | tail -n 5 | sed 's/^/      /'
    info "提示：看报错是哪个命令，对照 TODO 顺序检查路径是否写对、目录是否已经存在"
    return 0
  fi

  cat >"$TMPD/exp1.txt" <<'EOF'
./app
./app-backup
./app-backup/config
./app-backup/config/app.conf
./app-backup/config/app.conf.bak
./app-backup/data
./app-backup/data/cache
./app-backup/logs
./app-backup/logs/app.log
./app/config
./app/config/app.conf
./app/config/app.conf.bak
./app/data
./app/data/cache
./app/logs
./app/logs/app-2026-12-07.log
EOF
  section "$TMPD/run1.txt" TREE >"$TMPD/got1.txt"
  if diff -q "$TMPD/exp1.txt" "$TMPD/got1.txt" >/dev/null; then
    ok "练习1 目录结构完全正确"
  else
    bad "练习1 最终目录结构不对（/tmp/day07/ex1）"
    show_diff "$TMPD/exp1.txt" "$TMPD/got1.txt"
    if grep -q '^\./app-backup/app' "$TMPD/got1.txt"; then
      info "提示：出现了 app-backup/app/…，说明 app-backup 在复制前已经存在，cp 把 app 放进了它里面"
    fi
    if grep -q 'app-backup/logs/app-2026-12-07.log' "$TMPD/got1.txt"; then
      info "提示：app-backup 里也被改名了——TODO 4（备份）必须在 TODO 5（改名）之前执行"
    fi
    if ! grep -q 'app.conf.bak' "$TMPD/got1.txt"; then
      info "提示：缺 app.conf.bak，检查 TODO 3 的 cp 源路径和目标路径"
    fi
  fi
}

# =====================================================================
check_ex2() {
  local f=ex2_fix_organize.sh
  echo ""
  echo "【练习 2】$f"
  static_check "$f" "练习2" || return 0

  run_exercise "$f" 2
  local rc
  rc="$(run_rc "$TMPD/run2.txt")"
  if [ "$rc" != "0" ]; then
    section "$TMPD/run2.txt" ERR >"$TMPD/err2.txt"
    bad "练习2 脚本中途报错退出（退出码 $rc）。set -e 让它停在了第一个没修好的 BUG 上："
    tail -n 5 "$TMPD/err2.txt" | sed 's/^/      /'
    if grep -q "mkdir: cannot create directory" "$TMPD/err2.txt"; then
      info "→ BUG 1：父目录 archive/2026 不存在，mkdir 需要一个选项来「顺便建好父目录」"
    elif grep -q "cannot stat 'incoming/report'" "$TMPD/err2.txt"; then
      info "→ BUG 2：文件名里的空格把一个参数拆成了两个，给路径加双引号"
    elif grep -q "omitting directory" "$TMPD/err2.txt"; then
      info "→ BUG 3：cp 复制目录需要递归选项"
    elif grep -q "Is a directory" "$TMPD/err2.txt"; then
      info "→ BUG 4：rm 删除目录需要递归选项"
    fi
    return 0
  fi

  cat >"$TMPD/exp2.txt" <<'EOF'
./archive
./archive/2026
./archive/2026/12
./archive/2026/12/a.log
./archive/2026/12/b.log
./archive/2026/12/configs
./archive/2026/12/configs/db.conf
./archive/2026/12/report 2026.txt
./incoming
./incoming/configs
./incoming/configs/db.conf
EOF
  section "$TMPD/run2.txt" TREE >"$TMPD/got2.txt"
  if diff -q "$TMPD/exp2.txt" "$TMPD/got2.txt" >/dev/null; then
    ok "练习2 4 处 BUG 全部修好，结果正确"
  else
    bad "练习2 脚本跑通了，但最终结果不对（/tmp/day07/ex2）"
    show_diff "$TMPD/exp2.txt" "$TMPD/got2.txt"
    if ! grep -q '^\./incoming/configs/db.conf$' "$TMPD/got2.txt"; then
      info "提示：incoming/configs 不见了——BUG 3 要求的是「复制」，不是移动"
    fi
    if grep -q '^\./incoming/tmp' "$TMPD/got2.txt"; then
      info "提示：incoming/tmp 还在——BUG 4 的删除没生效"
    fi
    info "提示：只改 BUG 下面那一行，不要删行"
  fi
}

# =====================================================================
check_ex3() {
  local f=ex3_log_janitor.sh
  echo ""
  echo "【练习 3】$f"
  static_check "$f" "练习3" || return 0

  if code_of "$f" | grep -Eq '^[[:space:]]*mv[[:space:]]'; then
    bad "练习3 TODO6 要求用 find ... -exec mv 一次完成移动，不准手写 mv 命令"
  elif code_of "$f" | grep -Eq 'find[[:space:]].*-exec[[:space:]]+mv[[:space:]]'; then
    ok "练习3 TODO6 用了 find -exec mv"
  else
    bad "练习3 TODO6 没找到 find ... -exec mv ... 的写法（见 README 第 9 节 -exec）"
  fi

  run_exercise "$f" 3
  local rc
  rc="$(run_rc "$TMPD/run3.txt")"
  if [ "$rc" != "0" ]; then
    bad "练习3 脚本运行失败（退出码 $rc），错误信息："
    section "$TMPD/run3.txt" ERR | tail -n 5 | sed 's/^/      /'
    info "提示：find 报 missing argument to '-exec' 说明结尾少了 \\; 或 +；cp/mv 报错先检查目标目录是否已 mkdir"
    return 0
  fi

  # 把输出按「== N.」标题分段，每行打上段号；统一去掉 ./ 和绝对路径前缀，再排序
  section "$TMPD/run3.txt" OUT | awk '
    /^== [0-9]+\./ { s = $2; sub(/\./, "", s); next }
    /^练习 3 执行完毕/ { next }
    s != "" {
      line = $0
      sub(/^\/tmp\/day07\/ex3\//, "", line)
      sub(/^\.\//, "", line)
      print "S" s " " line
    }
  ' | LC_ALL=C sort >"$TMPD/got3.txt"

  cat >"$TMPD/exp3.txt" <<'EOF'
S1 logs/app/app-2026-11-01.log
S1 logs/app/app-today.log
S1 logs/legacy/old.log
S1 logs/nginx/access-old.log
S1 logs/nginx/access.log
S1 logs/nginx/error.log
S2 logs/app/app-2026-11-01.log
S2 logs/legacy/old.log
S2 logs/nginx/access-old.log
S3 logs/app/app-today.log
S3 logs/nginx/access.log
S3 logs/nginx/error.log
S4 logs/nginx/access-old.log
S4 logs/readme.txt
S8 tmp/a.tmp
S8 tmp/b.tmp
EOF

  local s hint
  for s in 1 2 3 4 8; do
    grep "^S$s " "$TMPD/exp3.txt" >"$TMPD/e.txt" || true
    grep "^S$s " "$TMPD/got3.txt" >"$TMPD/g.txt" || true
    if diff -q "$TMPD/e.txt" "$TMPD/g.txt" >/dev/null; then
      ok "练习3 TODO$s 输出正确"
    else
      case $s in
        1) hint="要同时满足：起点 logs、只要普通文件（-type f，排除名叫 backup.log 的目录）、名字匹配 '*.log'" ;;
        2) hint="「超过 7 天」是 -mtime +7（加号=超过，减号=以内）" ;;
        3) hint="「1 天以内」是 -mtime -1" ;;
        4) hint="大于 1M 用 -size +1M，并且只要普通文件；不要加 -name 限制" ;;
        8) hint="用 -print -delete 边打印边删，-delete 必须放在所有筛选条件之后" ;;
      esac
      bad "练习3 TODO$s 输出不对。$hint"
      show_diff "$TMPD/e.txt" "$TMPD/g.txt"
    fi
  done

  cat >"$TMPD/exp3tree.txt" <<'EOF'
./archive
./archive/access-old.log
./archive/app-2026-11-01.log
./archive/old.log
./backup
./backup/logs-before
./backup/logs-before/app
./backup/logs-before/app/app-2026-11-01.log
./backup/logs-before/app/app-today.log
./backup/logs-before/backup.log
./backup/logs-before/legacy
./backup/logs-before/legacy/old.log
./backup/logs-before/nginx
./backup/logs-before/nginx/access-old.log
./backup/logs-before/nginx/access.log
./backup/logs-before/nginx/error.log
./backup/logs-before/readme.txt
./logs
./logs/app
./logs/app/app-today.log
./logs/nginx
./logs/nginx/access.log
./logs/nginx/error.log
./logs/readme.txt
./tmp
./tmp/keep.txt
EOF
  section "$TMPD/run3.txt" TREE >"$TMPD/got3tree.txt"
  if diff -q "$TMPD/exp3tree.txt" "$TMPD/got3tree.txt" >/dev/null; then
    ok "练习3 TODO5–8 执行后的目录结构正确"
  else
    bad "练习3 TODO5–8 执行后的目录结构不对（/tmp/day07/ex3）"
    show_diff "$TMPD/exp3tree.txt" "$TMPD/got3tree.txt"
    if grep -q '^\./backup/logs-before/logs' "$TMPD/got3tree.txt"; then
      info "提示：备份多套了一层 logs——backup/logs-before 在 cp 之前已经存在了"
    fi
    if grep -q '^\./logs/legacy' "$TMPD/got3tree.txt" || grep -q '^\./logs/backup.log' "$TMPD/got3tree.txt"; then
      info "提示：logs/legacy 或 logs/backup.log 还在——TODO7 要删 logs 下的空目录（-type d -empty -delete）"
    fi
    if ! grep -q '^\./tmp/keep.txt$' "$TMPD/got3tree.txt"; then
      info "提示：tmp/keep.txt 被删了——TODO8 的 -delete 写在了筛选条件前面，find 会把每个东西都先删掉再判断"
    fi
    if [ ! -s "$TMPD/got3tree.txt" ] || ! grep -q '^\./logs$' "$TMPD/got3tree.txt"; then
      info "提示：logs 被删没了？-delete 写在筛选条件前面会删掉全部，参见 README 常见坑"
    fi
  fi

  # 备份必须保留修改时间：30 天前的 4 个文件，在备份里也应该是 30 天前
  local old_count
  old_count="$(section "$TMPD/run3.txt" OLD | grep -c . || true)"
  if [ "$old_count" = "4" ]; then
    ok "练习3 TODO5 备份保留了修改时间"
  else
    bad "练习3 TODO5 备份没有保留修改时间（备份里超过 7 天的文件应有 4 个，实际 $old_count 个）。cp -r 会把时间改成现在，要用 cp -a"
  fi
}

# =====================================================================
need_tools
echo "Day 07 · Linux 第 2 课 · 文件与目录操作 —— 检查开始"
check_ex1
check_ex2
check_ex3

echo ""
echo "--------------------------------------------"
echo "通过 $PASS 项，失败 $FAIL 项"
if [ "$FAIL" -eq 0 ]; then
  green "全部通过。提交：git add . && git commit -m \"day07 文件与目录操作\" && git push"
  exit 0
fi
red "还有没过的，按上面的提示改完再跑 bash check.sh"
exit 1
