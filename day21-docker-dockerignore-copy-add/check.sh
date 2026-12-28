#!/usr/bin/env bash
# Day 21 · Docker 第 4 课 · 自动检查
#
# 用法（在本课文件夹 day21-docker-dockerignore-copy-add 里运行）：
#   bash check.sh      # 检查全部 3 题
#   bash check.sh 2    # 只检查第 2 题
#
# 原理：每道题先复制一份到临时目录，在副本里额外造出 .git、.env、日志等「垃圾文件」，
#       然后真实执行 docker build，再进容器看镜像里到底有哪些文件。
#       你的仓库里不会多出任何文件；检查结束后临时目录和镜像都会被删掉。
#
# 兼容 macOS 自带的 bash 3.2。

set -euo pipefail
export NO_COLOR=1   # 让 docker build 日志不带颜色控制符，便于阅读

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ONLY="${1:-}"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/day21.XXXXXX")"
PASS=0
FAIL=0
EX_OK=1

cleanup() {
  local img
  for img in day21-ex1 day21-ex2 day21-ex3 day21-ctx; do
    docker image rm -f "$img" >/dev/null 2>&1 || true
  done
  rm -rf "$WORK"
}
trap cleanup EXIT

# ---------- 小工具 ----------

ok()  { printf '  ✓ %s\n' "$1"; }
bad() { printf '  ✗ %s\n' "$1"; EX_OK=0; }

need_tool() {
  # $1 = 命令名，$2 = 安装提示
  if ! command -v "$1" >/dev/null 2>&1; then
    printf '缺少工具 %s。安装方法：%s\n' "$1" "$2" >&2
    exit 1
  fi
}

finish_exercise() {
  # $1 = 题号
  if [ "$EX_OK" -eq 1 ]; then
    printf '  → 练习 %s 通过 ✓\n\n' "$1"
    PASS=$((PASS + 1))
  else
    printf '  → 练习 %s 未通过 ✗（按上面 ✗ 的提示改，改完再跑 bash check.sh %s）\n\n' "$1" "$1"
    FAIL=$((FAIL + 1))
  fi
}

stage() {
  # 把练习文件夹 $1 复制到临时目录 $2（连隐藏文件一起）
  mkdir -p "$2"
  cp -R "$SCRIPT_DIR/$1/." "$2/"
}

build_image() {
  # $1 = 镜像名，$2 = 构建上下文目录。失败时打印日志最后 15 行。
  local log="$WORK/$1.build.log"
  if docker build -t "$1" "$2" >"$log" 2>&1; then
    return 0
  fi
  printf '    docker build 失败，日志最后 15 行：\n'
  tail -n 15 "$log" | sed 's/^/      | /'
  return 1
}

list_context() {
  # 列出构建上下文 $1 里「真正会发给 Docker」的文件（已应用 .dockerignore）。
  # 做法：用一个放在上下文之外的 Dockerfile，把整个上下文 COPY 进镜像再列出来。
  # 这就是 README 3.4 节讲的自查技巧。
  local tools="$WORK/tools"
  mkdir -p "$tools"
  printf 'FROM alpine:3.20\nCOPY . /ctx\n' >"$tools/ctx.Dockerfile"
  if ! docker build -f "$tools/ctx.Dockerfile" -t day21-ctx "$1" >"$WORK/ctx.build.log" 2>&1; then
    printf '    列出构建上下文失败，日志最后 10 行：\n' >&2
    tail -n 10 "$WORK/ctx.build.log" | sed 's/^/      | /' >&2
    return 1
  fi
  docker run --rm day21-ctx find /ctx -type f | sed 's#^/ctx/##' | sort
}

has_line() {
  # $1 = 多行文本，$2 = 要找的一整行。找到返回 0。
  grep -qxF "$2" <<<"$1"
}

run_hadolint() {
  # $1 = Dockerfile 路径。把 hadolint 的输出存到 HADOLINT_OUT，返回 hadolint 的退出码。
  local rc=0
  HADOLINT_OUT="$(hadolint --no-color "$1" 2>&1)" || rc=$?
  return "$rc"
}

# ---------- 环境检查 ----------

need_tool docker "brew install --cask docker   （装完打开 Docker Desktop）"
need_tool hadolint "brew install hadolint"
if ! docker info >/dev/null 2>&1; then
  echo "Docker 没在运行：先打开 Docker Desktop，等菜单栏的鲸鱼图标停止跳动后再运行本脚本。" >&2
  exit 1
fi

echo "Day 21 · Docker 第 4 课 · .dockerignore 与 COPY vs ADD"
echo "（第一次运行会拉取 nginx:1.27-alpine 和 alpine:3.20，需要一点时间）"
echo

# ---------- 练习 1 ----------

check_ex1() {
  echo "练习 1：ex1-dockerignore/.dockerignore"
  EX_OK=1
  local ctx="$WORK/ex1"
  stage ex1-dockerignore "$ctx"

  # 造出真实项目里常见的「不该进镜像」的东西
  mkdir -p "$ctx/.git" "$ctx/logs"
  printf 'ref: refs/heads/main\n' >"$ctx/.git/HEAD"
  printf 'DB_PASSWORD=pretend-this-is-real\n' >"$ctx/.env"
  printf 'debug output\n' >"$ctx/debug.log"
  printf 'app output\n' >"$ctx/logs/app.log"

  if ! build_image day21-ex1 "$ctx"; then
    bad "构建失败。检查 .dockerignore 每一行是不是只有一条规则、有没有多余的字符。"
    finish_exercise 1
    return
  fi

  local files
  files="$(docker run --rm day21-ex1 find /usr/share/nginx/html -type f | sed 's#^/usr/share/nginx/html/##' | sort)"

  if has_line "$files" ".git/HEAD"; then
    bad "TODO 1：.git 目录进了镜像（任何人访问 http://你的站点/.git/HEAD 都能拿到）。在 TODO 1 下面写一行：.git"
  else
    ok "TODO 1：.git 已排除"
  fi

  if has_line "$files" ".env"; then
    bad "TODO 2：.env 进了镜像，数据库密码会被公开。在 TODO 2 下面写一行：.env"
  else
    ok "TODO 2：.env 已排除"
  fi

  if has_line "$files" "debug.log"; then
    bad "TODO 3：根目录的 debug.log 进了镜像。TODO 3 的规则要能匹配 .log 结尾的文件。"
  elif has_line "$files" "logs/app.log"; then
    bad "TODO 3：根目录的 debug.log 排除了，但子目录里的 logs/app.log 还在。*.log 只匹配根目录，要匹配任意层级得在前面加 **/"
  else
    ok "TODO 3：所有层级的 .log 已排除"
  fi

  if has_line "$files" "notes/todo.md"; then
    bad "TODO 4：notes/todo.md（内部待办）进了镜像。第 1 行要把整个 notes 目录排除。"
  elif ! has_line "$files" "notes/CHANGELOG.md"; then
    bad "TODO 4：notes/CHANGELOG.md 也被排除了。第 2 行用 ! 开头把它放回来，并且这一行必须写在排除 notes 那一行的下面（后写的规则覆盖先写的）。"
  else
    ok "TODO 4：notes 已排除，CHANGELOG.md 保留"
  fi

  if has_line "$files" "Dockerfile" || has_line "$files" ".dockerignore"; then
    bad "示例行被删了：Dockerfile / .dockerignore 进了镜像。把文件开头那两行示例恢复。"
  fi

  if ! has_line "$files" "index.html" || ! has_line "$files" "css/style.css"; then
    bad "正常的网站文件（index.html 或 css/style.css）被排除了，规则写得太宽。检查有没有写成 * 或 css 之类。"
  else
    ok "正常网站文件 index.html、css/style.css 都在"
  fi

  finish_exercise 1
}

# ---------- 练习 2 ----------

check_ex2() {
  echo "练习 2：ex2-copy-fix/（Dockerfile + .dockerignore 改错）"
  EX_OK=1
  local ctx="$WORK/ex2"
  stage ex2-copy-fix "$ctx"
  printf 'fake photoshop file\n' >"$ctx/assets/logo.psd"

  # 1) 静态检查：hadolint
  if run_hadolint "$ctx/Dockerfile"; then
    ok "hadolint 零警告"
  else
    if grep -q 'DL3020' <<<"$HADOLINT_OUT"; then
      bad "错误 1：还在用 ADD 复制普通目录（hadolint DL3020）。把那一行的 ADD 改成 COPY，后面的路径不变。"
    fi
    if grep -q 'DL3021' <<<"$HADOLINT_OUT"; then
      bad "错误 4：COPY 多个源文件时，目标必须以 / 结尾（hadolint DL3021）。把 ./docs 改成 ./docs/"
    fi
    if grep -qv -e 'DL3020' -e 'DL3021' <<<"$HADOLINT_OUT"; then
      bad "hadolint 还有别的警告，说明你改动了不该改的行。原始输出："
      printf '%s\n' "$HADOLINT_OUT" | sed 's/^/      | /'
    fi
  fi

  # 2) 构建上下文：banner.txt 要在，logo.psd 不能在
  local ctxfiles
  if ! ctxfiles="$(list_context "$ctx")"; then
    bad "无法列出构建上下文（看上面的日志）。"
    finish_exercise 2
    return
  fi
  if ! has_line "$ctxfiles" "assets/banner.txt"; then
    bad "错误 2：assets/banner.txt 被 .dockerignore 排除了。把 .dockerignore 里的 assets 改成只排除 assets 目录里 .psd 结尾的文件。"
  elif has_line "$ctxfiles" "assets/logo.psd"; then
    bad "错误 2 改过头了：设计稿 assets/logo.psd 进了构建上下文。不要删掉那一行，而是把它改成只匹配 assets 目录下的 *.psd"
  else
    ok "错误 2：.dockerignore 只排除了 .psd，banner.txt 保留"
  fi

  # 3) 真实构建 + 看镜像里 /app 的文件
  if ! build_image day21-ex2 "$ctx"; then
    if grep -q 'banner.txt' "$WORK/day21-ex2.build.log"; then
      bad "构建失败：COPY assets/banner.txt 找不到文件 —— 这正是错误 2 的症状，去改 .dockerignore。"
    else
      bad "构建失败，看上面的日志定位是哪一行。"
    fi
    finish_exercise 2
    return
  fi

  local files
  files="$(docker run --rm day21-ex2 find /app -type f | sort)"

  if has_line "$files" "/app/static/index.html"; then
    ok "错误 3：/app/static/index.html 位置正确"
  elif has_line "$files" "/app/index.html"; then
    bad "错误 3：static 目录里的「内容」被直接倒进了 /app，得到的是 /app/index.html。COPY 一个目录只会复制它的内容，目标要写成 ./static/"
  else
    bad "错误 3：镜像里找不到 /app/static/index.html。"
  fi

  if has_line "$files" "/app/docs/guide.txt" && has_line "$files" "/app/docs/faq.txt"; then
    ok "错误 4：/app/docs/ 是目录，里面有 guide.txt 和 faq.txt"
  else
    bad "错误 4：/app/docs 下面没有那两个文件（目标没以 / 结尾时，docs 会被当成一个「文件名」）。把 ./docs 改成 ./docs/"
  fi

  if has_line "$files" "/app/config/app.conf" && has_line "$files" "/app/banner.txt"; then
    ok "/app/config/app.conf 和 /app/banner.txt 都在"
  else
    bad "/app/config/app.conf 或 /app/banner.txt 不见了 —— 你可能改了不该改的路径。"
  fi

  local count
  count="$(printf '%s\n' "$files" | grep -c . || true)"
  if [ "$count" -ne 5 ]; then
    bad "/app 下应该正好 5 个文件，实际是 $count 个："
    printf '%s\n' "$files" | sed 's/^/      | /'
  fi

  finish_exercise 2
}

# ---------- 练习 3 ----------

check_ex3() {
  echo "练习 3：ex3-vendor-site/（Dockerfile + .dockerignore 小实战）"
  EX_OK=1
  local ctx="$WORK/ex3"
  local df="$ctx/Dockerfile"
  stage ex3-vendor-site "$ctx"
  mkdir -p "$ctx/drafts"
  printf 'API_KEY=pretend-this-is-real\n' >"$ctx/.env"
  printf 'debug output\n' >"$ctx/debug.log"
  printf '<h1>还没写完的页面</h1>\n' >"$ctx/drafts/wip.html"

  # 1) Dockerfile 静态检查
  if grep -qE '^[[:space:]]*FROM[[:space:]]+nginx:1\.27-alpine([[:space:]]|$)' "$df"; then
    ok "验收 1：基础镜像 nginx:1.27-alpine"
  else
    bad "验收 1：没找到 FROM nginx:1.27-alpine（TODO 1）。注意镜像名和 tag 要一字不差。"
  fi

  if grep -qiE '^[[:space:]]*(COPY|ADD)[[:space:]]+\./?[[:space:]]' "$df"; then
    bad "验收 6：用了 COPY . 或 ADD . —— 这会把整个目录都复制进去。每个文件单独写一行 COPY/ADD。"
  else
    ok "验收 6：没有整目录复制"
  fi

  local run_line conf_line add_line
  run_line="$(grep -nE '^[[:space:]]*RUN[[:space:]]+nginx[[:space:]]+-t[[:space:]]*$' "$df" | head -n 1 | cut -d: -f1 || true)"
  conf_line="$(grep -nE '^[[:space:]]*COPY[[:space:]].*default\.conf' "$df" | head -n 1 | cut -d: -f1 || true)"
  add_line="$(grep -nE '^[[:space:]]*ADD[[:space:]]+site\.tar\.gz[[:space:]]' "$df" | head -n 1 | cut -d: -f1 || true)"

  if [ -n "$run_line" ]; then
    ok "验收 3：构建时执行 nginx -t"
  else
    bad "验收 3：没找到 RUN nginx -t 这一行（TODO 3）。"
  fi

  if [ -z "$add_line" ]; then
    if grep -qE '^[[:space:]]*COPY[[:space:]]+site\.tar\.gz' "$df"; then
      bad "验收 5：用 COPY 复制 site.tar.gz 只会得到一个压缩包文件，不会解压。这里正是 ADD 唯一该用的场景。"
    else
      bad "验收 5：没找到 ADD site.tar.gz ... 这一行（TODO 5）。"
    fi
  elif [ -n "$conf_line" ] && [ -n "$run_line" ] && { [ "$add_line" -lt "$conf_line" ] || [ "$add_line" -lt "$run_line" ]; }; then
    bad "验收 7：ADD site.tar.gz 写在了配置相关步骤的前面。它每周都变，放前面会让后面每一层的缓存都失效，把它挪到最后。"
  else
    ok "验收 7：site.tar.gz 在配置步骤之后"
  fi

  if run_hadolint "$df"; then
    ok "验收 8：hadolint 零警告"
  else
    bad "验收 8：hadolint 有警告（DL3020 表示用 ADD 复制了普通文件，应改用 COPY）。原始输出："
    printf '%s\n' "$HADOLINT_OUT" | sed 's/^/      | /'
  fi

  # 2) 构建上下文：只能有 3 个需要的文件（Dockerfile/.dockerignore 允许出现）
  local ctxfiles extra
  if ! ctxfiles="$(list_context "$ctx")"; then
    bad "无法列出构建上下文（看上面的日志）。"
    finish_exercise 3
    return
  fi
  extra="$(printf '%s\n' "$ctxfiles" | grep -vxF -e default.conf -e robots.txt -e site.tar.gz -e Dockerfile -e .dockerignore || true)"
  if [ -n "$extra" ]; then
    bad "TODO 6：这些不需要的文件进了构建上下文（白名单第一行应该排除所有东西）："
    printf '%s\n' "$extra" | sed 's/^/      | /'
  else
    ok "TODO 6：不需要的文件（.env、debug.log、drafts/）都没进上下文"
  fi
  local f missing=""
  for f in default.conf robots.txt site.tar.gz; do
    if ! has_line "$ctxfiles" "$f"; then
      missing="$missing $f"
    fi
  done
  if [ -n "$missing" ]; then
    bad "TODO 7：这些需要的文件没放回来：$missing（每个文件写一行，以 ! 开头，并且写在排除一切那一行的下面）"
  else
    ok "TODO 7：default.conf、robots.txt、site.tar.gz 都在上下文里"
  fi

  # 3) 真实构建 + 检查镜像内容
  if ! build_image day21-ex3 "$ctx"; then
    bad "构建失败，看上面的日志定位是哪一行（如果是 not found，多半是 .dockerignore 没把文件放回来）。"
    finish_exercise 3
    return
  fi

  local html
  html="$(docker run --rm day21-ex3 find /usr/share/nginx/html -type f | sed 's#^/usr/share/nginx/html/##' | sort)"
  local index_html conf
  index_html="$(docker run --rm day21-ex3 cat /usr/share/nginx/html/index.html 2>/dev/null || true)"
  conf="$(docker run --rm day21-ex3 cat /etc/nginx/conf.d/default.conf 2>/dev/null || true)"

  if has_line "$html" "site.tar.gz"; then
    bad "验收 5：网站目录里出现了 site.tar.gz 压缩包本身。原因二选一：用 COPY 复制了它（改成 ADD），或者 COPY . 把它原样又复制了一份（见验收 6）。"
  elif has_line "$html" "assets/app.css" && grep -q 'Vendor Site v1' <<<"$index_html"; then
    ok "验收 5：site.tar.gz 已解压（index.html、assets/app.css 就位）"
  else
    bad "验收 5：网站目录里没有解压出来的 index.html / assets/app.css。确认 ADD 的目标是 /usr/share/nginx/html/（以 / 结尾）。"
  fi

  if has_line "$html" "robots.txt"; then
    ok "验收 4：robots.txt 就位"
  else
    bad "验收 4：/usr/share/nginx/html/robots.txt 不存在（TODO 4）。"
  fi

  if grep -q 'drills-day21' <<<"$conf"; then
    ok "验收 2：default.conf 已替换成我们自己的配置"
  else
    bad "验收 2：镜像里的 /etc/nginx/conf.d/default.conf 还是 nginx 自带的那份（TODO 2）。目标路径要写完整的文件路径。"
  fi

  if docker run --rm day21-ex3 nginx -t >"$WORK/nginx-t.log" 2>&1; then
    ok "运行时 nginx -t 通过"
  else
    bad "运行时 nginx -t 失败："
    tail -n 5 "$WORK/nginx-t.log" | sed 's/^/      | /'
  fi

  finish_exercise 3
}

# ---------- 主流程 ----------

case "$ONLY" in
  "") check_ex1; check_ex2; check_ex3 ;;
  1) check_ex1 ;;
  2) check_ex2 ;;
  3) check_ex3 ;;
  *) echo "用法：bash check.sh [1|2|3]" >&2; exit 2 ;;
esac

echo "总计：通过 $PASS 题，未通过 $FAIL 题"
if [ "$FAIL" -gt 0 ]; then
  exit 1
fi
echo "全部通过。git add、commit、push 收工。"
