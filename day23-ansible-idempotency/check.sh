#!/usr/bin/env bash
# Day 23 · Ansible 第 4 课 · 幂等性 —— 自动检查
# 用法：bash check.sh        检查全部 3 题
#       bash check.sh 2      只检查第 2 题
# 兼容 macOS 自带 bash 3.2
set -euo pipefail

cd "$(dirname "$0")"
LESSON_DIR="$(pwd)"
SANDBOX="$LESSON_DIR/sandbox"
INV="inventory.ini"
LOG_DIR="$SANDBOX/.check-logs"

# 让 ansible 输出稳定、可解析
export ANSIBLE_NOCOLOR=1
export ANSIBLE_FORCE_COLOR=0
export ANSIBLE_STDOUT_CALLBACK=default
export ANSIBLE_RETRY_FILES_ENABLED=0
export ANSIBLE_LOCALHOST_WARNING=0

PASS=0
FAIL=0

# 每道题在子 shell 里检查：fail 打印原因后直接 exit 1，结束这道题，不影响其它题
ok()   { echo "  ✓ $1"; }
fail() {
    echo "✗ 未通过"
    echo "  原因：$1"
    exit 1
}

need_tool() {
    local tool="$1" hint="$2"
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "✗ 找不到命令：$tool"
        echo "  安装方法：$hint"
        exit 2
    fi
}

need_tool ansible-playbook "brew install ansible"
need_tool ssh-keygen "macOS 自带；Linux 上 apt-get install -y openssh-client"

# 跨平台取文件权限（macOS: stat -f；Linux: stat -c）
file_mode() {
    if stat -f '%Lp' "$1" >/dev/null 2>&1; then
        stat -f '%Lp' "$1"
    else
        stat -c '%a' "$1"
    fi
}

# 运行一次 playbook，把输出存到日志里；成功返回 0
# 参数：$1 = playbook 文件名，$2 = 日志名
run_play() {
    local play="$1" log="$LOG_DIR/$2.log"
    if ansible-playbook -i "$INV" "$play" >"$log" 2>&1; then
        return 0
    fi
    return 1
}

# 从日志的 PLAY RECAP 里取 changed= / failed= 的数字
recap_value() {
    local key="$1" log="$LOG_DIR/$2.log"
    grep -E '^localhost[[:space:]]+:' "$log" | tail -n 1 | sed -n "s/.*${key}=\([0-9][0-9]*\).*/\1/p"
}

show_log_tail() {
    echo "    ---- 最后 15 行 ansible 输出（完整日志：sandbox/.check-logs/$1.log）----"
    tail -n 15 "$LOG_DIR/$1.log" | sed 's/^/    | /'
}

syntax_ok() {
    local play="$1" name="$2"
    if ! ansible-playbook -i "$INV" "$play" --syntax-check >"$LOG_DIR/$name-syntax.log" 2>&1; then
        show_log_tail "$name-syntax"
        return 1
    fi
    return 0
}

# ---------------------------------------------------------------------------
check_ex1() {
    local play="ex1_fill.yml" dir="$SANDBOX/ex1/app" c2 c3 mode content
    rm -rf "$SANDBOX/ex1"

    grep -v '^[[:space:]]*#' "$play" | grep '__TODO__' >/dev/null && fail "练习 1：文件里还有 __TODO__ 没替换（共 5 处，连同引号一起替换）"
    syntax_ok "$play" ex1 || fail "练习 1：YAML 语法检查没过。多半是引号没配对或缩进被改动了，看上面的输出定位行号"

    run_play "$play" ex1-run1 || { show_log_tail ex1-run1; fail "练习 1：第一次运行就失败了。看上面 fatal: 那一行，通常是 state 或 mode 的值写错"; }
    [ -d "$dir" ] || fail "练习 1：sandbox/ex1/app 不是目录 → TODO(1) 的 state 应该是 file 模块表示「目录」的那个值"
    content="$(cat "$dir/app.conf")"
    [ "$content" = "$(printf 'name=demo\nport=8080')" ] || fail "练习 1：app.conf 内容不对（不要改 content: 那几行）"
    mode="$(file_mode "$dir/app.conf")"
    [ "$mode" = "644" ] || fail "练习 1：app.conf 的权限是 $mode，要求 644（rw-r--r--）→ TODO(2) 写成 \"0644\"，带引号"
    [ "$(cat "$dir/runtime.env")" = "MAX_CONN=100" ] || fail "练习 1：runtime.env 内容应该正好是一行 MAX_CONN=100 → 检查 TODO(5) 的 line"
    ok "练习 1：第一次运行成功，文件内容和权限都对"

    run_play "$play" ex1-run2 || { show_log_tail ex1-run2; fail "练习 1：第二次运行失败了"; }
    c2="$(recap_value changed ex1-run2)"
    [ "$c2" = "0" ] || fail "练习 1：第二次运行 changed=$c2，要求 0。在输出里找标着 changed: 的 task，就是它不幂等"
    ok "练习 1：第二次运行 changed=0（幂等）"

    # 漂移测试：有人手动把 MAX_CONN 改成 10，还加了一行别的
    printf 'MAX_CONN=10\nDEBUG=false\n' >"$dir/runtime.env"
    run_play "$play" ex1-run3 || { show_log_tail ex1-run3; fail "练习 1：漂移修复那次运行失败了"; }
    c3="$(recap_value changed ex1-run3)"
    content="$(cat "$dir/runtime.env")"
    if [ "$content" != "$(printf 'MAX_CONN=100\nDEBUG=false')" ]; then
        echo "    runtime.env 现在的内容是："
        sed 's/^/    | /' "$dir/runtime.env"
        fail "练习 1：手动改成 MAX_CONN=10 后再跑，应该把那一行原地改成 MAX_CONN=100，并保留 DEBUG=false。如果出现两行 MAX_CONN，说明 TODO(4) 的 regexp 没匹配上，应写 \"^MAX_CONN=\""
    fi
    [ "$c3" = "1" ] || fail "练习 1：漂移修复那次 changed=$c3，应该正好是 1（只改了 runtime.env）"
    ok "练习 1：配置漂移被自动纠正，且只改了 1 处"
}

# ---------------------------------------------------------------------------
check_ex2() {
    local play="ex2_fix.yml" dir="$SANDBOX/ex2" c2 n
    rm -rf "$SANDBOX/ex2"

    if grep -Eq '^[[:space:]]*ansible\.builtin\.shell:|^[[:space:]]*shell:' "$play"; then
        fail "练习 2：文件里还在用 shell 模块 → BUG 1 换成 ansible.builtin.file，BUG 2 换成 ansible.builtin.lineinfile"
    fi
    syntax_ok "$play" ex2 || fail "练习 2：YAML 语法检查没过，看上面的输出定位行号（多半是缩进：模块参数要比模块名多缩进 2 格）"

    run_play "$play" ex2-run1 || { show_log_tail ex2-run1; fail "练习 2：第一次运行就失败了，看上面 fatal: 那一行"; }
    [ -d "$dir/logs" ] || fail "练习 2：sandbox/ex2/logs 目录没建出来 → BUG 1 的 file 模块 state 要用目录"
    [ "$(file_mode "$dir/logs")" = "755" ] || fail "练习 2：logs 目录权限应为 755 → BUG 1 加上 mode: \"0755\""
    [ -f "$dir/deploy_key" ] || fail "练习 2：sandbox/ex2/deploy_key 没生成 → BUG 4 的 cmd: 写错了？"
    ok "练习 2：第一次运行成功"

    run_play "$play" ex2-run2 || {
        show_log_tail ex2-run2
        if grep -q 'Overwrite' "$LOG_DIR/ex2-run2.log"; then
            fail "练习 2：第二次运行时 ssh-keygen 又执行了 → BUG 4 要加 creates: \"{{ playbook_dir }}/sandbox/ex2/deploy_key\"（和 cmd 同一层缩进）"
        fi
        fail "练习 2：第二次运行失败了，看上面 fatal: 那一行"
    }
    c2="$(recap_value changed ex2-run2)"
    if [ "$c2" != "0" ]; then
        if grep -A3 'Show OS kernel name' "$LOG_DIR/ex2-run2.log" | grep '^changed:' >/dev/null; then
            fail "练习 2：第二次运行 changed=$c2。uname 那个 task 还在报 changed → BUG 3 加一行 changed_when: false（和 ansible.builtin.command 同一层缩进）"
        fi
        fail "练习 2：第二次运行 changed=$c2，要求 0。在 ansible 输出里找标着 changed: 的 task"
    fi
    n="$(grep -c '^LOG_LEVEL=info$' "$dir/app.env" || true)"
    [ "$n" = "1" ] || fail "练习 2：跑了两次后 app.env 里有 $n 行 LOG_LEVEL=info，要求正好 1 行 → BUG 2 用 lineinfile 的 regexp + line"
    ok "练习 2：第二次运行 changed=0，app.env 只有一行 LOG_LEVEL=info"

    # 漂移测试：有人把 LOG_LEVEL 改成了 debug
    printf 'LOG_LEVEL=debug\n' >"$dir/app.env"
    run_play "$play" ex2-run3 || { show_log_tail ex2-run3; fail "练习 2：漂移修复那次运行失败了"; }
    [ "$(cat "$dir/app.env")" = "LOG_LEVEL=info" ] || fail "练习 2：有人把 app.env 改成 LOG_LEVEL=debug 后再跑，应该原地改回 LOG_LEVEL=info 且只有一行 → BUG 2 的 regexp 写成 \"^LOG_LEVEL=\""
    ok "练习 2：LOG_LEVEL=debug 被改回 info"
}

# ---------------------------------------------------------------------------
check_ex3() {
    local play="ex3_site.yml" site="$SANDBOX/ex3/site" c1 c2 c3 n
    rm -rf "$SANDBOX/ex3"

    if grep -Eq '^[[:space:]]*ansible\.builtin\.shell:|^[[:space:]]*shell:' "$play"; then
        fail "练习 3：规定禁止用 shell 模块，这 4 个任务用 file / copy / lineinfile / command 都能完成"
    fi
    n="$(grep -v '^[[:space:]]*#' "$play" | grep -c 'changed_when' || true)"
    [ "$n" = "0" ] && fail "练习 3：没找到 changed_when → 最后那个 ls -l 的 command task 是只读的，要加一行 changed_when: false（和 ansible.builtin.command 同一层缩进）"
    [ "$n" = "1" ] || fail "练习 3：changed_when 出现了 $n 次，要求正好 1 次，只加在最后那个 ls -l 的 command task 上。给 file/copy/lineinfile 加 changed_when: false 是在掩盖真实变更，删掉它们"
    syntax_ok "$play" ex3 || fail "练习 3：YAML 语法检查没过。最常见原因：某个 task 下面还没写模块（\"no module/action detected\"），或缩进不对"

    run_play "$play" ex3-run1 || { show_log_tail ex3-run1; fail "练习 3：第一次运行失败了，看上面 fatal: 那一行"; }
    c1="$(recap_value changed ex3-run1)"
    [ "$c1" = "3" ] || fail "练习 3：第一次运行 changed=$c1，应该是 3（建目录、复制 index.html、写 site.conf 各 1 次；ls 不算）"
    [ -d "$site" ] || fail "练习 3：sandbox/ex3/site 不是目录"
    [ "$(file_mode "$site")" = "755" ] || fail "练习 3：site 目录权限应为 755"
    cmp -s "$site/index.html" files/index.html || fail "练习 3：site/index.html 和 files/index.html 内容不一致 → copy 用 src: index.html"
    [ "$(file_mode "$site/index.html")" = "644" ] || fail "练习 3：index.html 权限应为 644"
    [ "$(cat "$site/site.conf")" = "listen=8080" ] || fail "练习 3：site.conf 应该正好是一行 listen=8080"
    [ "$(file_mode "$site/site.conf")" = "644" ] || fail "练习 3：site.conf 权限应为 644 → lineinfile 加 mode: \"0644\""
    ok "练习 3：第一次运行成功，changed=3，文件、内容、权限都对"

    run_play "$play" ex3-run2 || { show_log_tail ex3-run2; fail "练习 3：第二次运行失败了"; }
    c2="$(recap_value changed ex3-run2)"
    [ "$c2" = "0" ] || fail "练习 3：第二次运行 changed=$c2，要求 0。如果是 ls -l 那个 task 报 changed，给它加 changed_when: false"
    ok "练习 3：第二次运行 changed=0"

    # 漂移测试：有人把端口改成 80、加了一行 workers=4、还误删了 index.html
    printf 'listen=80\nworkers=4\n' >"$site/site.conf"
    rm -f "$site/index.html"
    run_play "$play" ex3-run3 || { show_log_tail ex3-run3; fail "练习 3：漂移修复那次运行失败了"; }
    c3="$(recap_value changed ex3-run3)"
    [ -f "$site/index.html" ] || fail "练习 3：被删掉的 index.html 没有恢复"
    if [ "$(cat "$site/site.conf")" != "$(printf 'listen=8080\nworkers=4')" ]; then
        echo "    site.conf 现在的内容是："
        sed 's/^/    | /' "$site/site.conf"
        fail "练习 3：site.conf 应该被修成 listen=8080 + workers=4 两行。出现两行 listen 说明 regexp 没匹配上，应写 \"^listen=\""
    fi
    [ "$c3" = "2" ] || fail "练习 3：漂移修复那次 changed=$c3，应该正好是 2（恢复 index.html + 改回 listen）"
    ok "练习 3：漂移被精准修复，changed=2，workers=4 保留"
}

# ---------------------------------------------------------------------------
run_check() {
    local n="$1"
    echo "── 练习 $n ─────────────────────────────"
    if ("check_ex$n"); then
        echo "✓ 练习 $n 通过"
        PASS=$((PASS + 1))
    else
        FAIL=$((FAIL + 1))
    fi
    echo
}

mkdir -p "$LOG_DIR"

if [ "$#" -gt 0 ]; then
    case "$1" in
        1 | 2 | 3) run_check "$1" ;;
        *)
            echo "用法：bash check.sh [1|2|3]"
            exit 2
            ;;
    esac
else
    run_check 1
    run_check 2
    run_check 3
fi

echo "结果：通过 $PASS，未通过 $FAIL"
[ "$FAIL" -eq 0 ]
