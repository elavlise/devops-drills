#!/usr/bin/env bash
# =====================================================================
# Day 13 检查器 —— 在 Mac 终端、本课文件夹里运行：  bash check.sh
#
# 它分两步：
#   1. 在 Mac 上用 bash -n 和 shellcheck 检查 3 个练习文件的语法和规范
#   2. 自动起一个 ubuntu:24.04 容器（只读挂载本文件夹），在 Linux 里
#      真实运行你的脚本，逐题比对输出和退出码
# 兼容 macOS 自带的 bash 3.2。
# =====================================================================
set -euo pipefail

cd "$(dirname "$0")"

IMAGE="ubuntu:24.04"
EXERCISES="ex1_view.sh ex2_fix.sh ex3_triage.sh"

# ---------------------------------------------------------------------
# 第一部分：Mac 端（宿主机）
# ---------------------------------------------------------------------
if [[ "${1:-}" != "--inner" ]]; then
  if [[ -f /.dockerenv ]]; then
    echo "✗ 你现在在容器里。请回到 Mac 终端，在本课文件夹运行：bash check.sh"
    exit 1
  fi

  if ! command -v docker >/dev/null 2>&1; then
    echo "✗ 找不到 docker。安装：brew install --cask docker，然后打开 Docker Desktop"
    exit 1
  fi
  if ! docker info >/dev/null 2>&1; then
    echo "✗ Docker 没在运行。先打开 Docker Desktop，等鲸鱼图标不再转圈再重试"
    exit 1
  fi
  if ! command -v shellcheck >/dev/null 2>&1; then
    echo "✗ 找不到 shellcheck。安装：brew install shellcheck"
    exit 1
  fi

  echo "== 第 1 步：语法与规范检查（Mac 上运行 bash -n + shellcheck）=="
  SC_FAIL=""
  for f in ${EXERCISES}; do
    if [[ ! -f "${f}" ]]; then
      echo "  ✗ ${f}：文件不存在（是不是改了文件名？）"
      SC_FAIL="${SC_FAIL} ${f}"
      continue
    fi
    if ! bash -n "${f}" 2>/tmp/day13_bash_n.txt; then
      echo "  ✗ ${f}：bash 语法错误 ↓"
      sed 's/^/      /' /tmp/day13_bash_n.txt
      SC_FAIL="${SC_FAIL} ${f}"
      continue
    fi
    if ! shellcheck "${f}" >/tmp/day13_sc.txt 2>&1; then
      echo "  ✗ ${f}：shellcheck 报了问题 ↓（按 SCxxxx 编号去 README『常见坑』或 shellcheck.net 查）"
      sed 's/^/      /' /tmp/day13_sc.txt
      SC_FAIL="${SC_FAIL} ${f}"
      continue
    fi
    echo "  ✓ ${f}"
  done
  rm -f /tmp/day13_bash_n.txt /tmp/day13_sc.txt

  echo
  echo "== 第 2 步：在 ${IMAGE} 容器里真实运行并比对 =="
  # :ro 只读挂载，检查过程不会改动你的文件
  exec docker run --rm \
    -e "SC_FAIL=${SC_FAIL}" \
    -v "${PWD}:/work:ro" -w /work \
    "${IMAGE}" bash check.sh --inner
fi

# ---------------------------------------------------------------------
# 第二部分：容器内（Linux）
# ---------------------------------------------------------------------
SC_FAIL="${SC_FAIL:-}"
PASS=0
FAIL=0
WORKDIR="$(mktemp -d)"
trap 'rm -rf "${WORKDIR}"' EXIT

# 从脚本输出里取出 "--- N ---" 与下一个分隔行之间的内容
section() {
  printf '%s\n' "$1" | awk -v n="$2" '
    $0 == "--- " n " ---" { f = 1; next }
    /^--- .* ---$/        { f = 0 }
    f'
}

# 把一段文本缩进后打印（最多 8 行），用来展示「期望/实际」
show() {
  local label="$1" text="$2"
  echo "      ${label}:"
  if [[ -z "${text}" ]]; then
    echo "        （空）"
  else
    printf '%s\n' "${text}" | head -n 8 | sed 's/^/        | /'
  fi
}

line_count() {
  if [[ -z "$1" ]]; then echo 0; else printf '%s\n' "$1" | awk 'END { print NR }'; fi
}

sc_failed() {
  case " ${SC_FAIL} " in
    *" $1 "*) return 0 ;;
    *) return 1 ;;
  esac
}

# 每道小题的结果：ok 计数，err 计数
ITEM_ERR=0
item_ok()  { echo "    ✓ $1"; }
item_bad() { echo "    ✗ $1"; echo "      → $2"; ITEM_ERR=$((ITEM_ERR + 1)); }

finish_exercise() {
  local name="$1" file="$2"
  if sc_failed "${file}"; then
    echo "    ✗ ${file} 没通过第 1 步的 bash -n / shellcheck（看上面 Mac 端的输出）"
    ITEM_ERR=$((ITEM_ERR + 1))
  fi
  if [[ "${ITEM_ERR}" -eq 0 ]]; then
    echo "  ✓ ${name} 通过"
    PASS=$((PASS + 1))
  else
    echo "  ✗ ${name} 未通过（${ITEM_ERR} 处问题）"
    FAIL=$((FAIL + 1))
  fi
  ITEM_ERR=0
  echo
}

LOGF="data/app.log"

# ============================ 练习 1 ============================
echo "-- 练习 1（ex1_view.sh）--"
rc=0
out="$(bash ex1_view.sh 2>&1)" || rc=$?
if [[ "${rc}" -ne 0 ]]; then
  item_bad "脚本退出码是 ${rc}，不是 0" "看下面哪一题之后就没输出了；常见原因：命令拼错、文件路径写错（应为 data/app.log）"
fi

# 期望值用 awk 独立算出来（不用你要写的那些命令）
exp1="$(awk 'NR <= 5' "${LOGF}")"
total_lines="$(awk 'END { print NR }' "${LOGF}")"
exp2="$(awk -v n="${total_lines}" 'NR > n - 3' "${LOGF}")"
exp3="$(awk '/ERROR/ { print NR ":" $0 }' "${LOGF}")"
exp4="$(awk '/ERROR/ { c++ } END { print c + 0 }' "${LOGF}")"
exp5="${total_lines}"
exp6="$(awk 'tolower($0) ~ /timeout/' "${LOGF}")"

got="$(section "${out}" 1)"
if [[ "${got}" == "${exp1}" ]]; then item_ok "第 1 题 前 5 行"
elif [[ -z "${got}" ]]; then item_bad "第 1 题没有输出" "TODO 1 还没写"
elif [[ "$(line_count "${got}")" -ne 5 ]]; then item_bad "第 1 题输出了 $(line_count "${got}") 行，应该正好 5 行" "head 用 -n 指定行数（README『head』一节）"
else item_bad "第 1 题行数对但内容不对" "要的是文件『开头』的 5 行，不是结尾"; show 期望 "${exp1}"; show 实际 "${got}"
fi

got="$(section "${out}" 2)"
if [[ "${got}" == "${exp2}" ]]; then item_ok "第 2 题 最后 3 行"
elif [[ -z "${got}" ]]; then item_bad "第 2 题没有输出" "TODO 2 还没写"
else item_bad "第 2 题不对" "要的是文件『最后』3 行：tail 加 -n 指定行数（README『tail』一节）"; show 期望 "${exp2}"; show 实际 "${got}"
fi

got="$(section "${out}" 3)"
if [[ "${got}" == "${exp3}" ]]; then item_ok "第 3 题 ERROR 行带行号"
elif [[ -z "${got}" ]]; then item_bad "第 3 题没有输出" "TODO 3 还没写"
elif [[ "${got}" != 7:* ]]; then item_bad "第 3 题每行前面没有行号（应形如 7:2026-...）" "grep 有个参数专门在前面加行号（README『grep 常用参数』表）"; show 实际 "${got}"
else item_bad "第 3 题行号有了但内容不对" "只要包含大写 ERROR 的行，应正好 6 行，不要加忽略大小写"; show 期望 "${exp3}"; show 实际 "${got}"
fi

got="$(section "${out}" 4)"
if [[ "${got}" == "${exp4}" ]]; then item_ok "第 4 题 ERROR 行数"
elif [[ -z "${got}" ]]; then item_bad "第 4 题没有输出" "TODO 4 还没写"
elif [[ "$(line_count "${got}")" -gt 1 ]]; then item_bad "第 4 题打印的是一行行日志，不是数量" "grep 有个参数只输出『匹配的行数』（README『grep 常用参数』表）"
else item_bad "第 4 题数字不对：期望 ${exp4}，实际 ${got}" "只数包含大写 ERROR 的行"
fi

got="$(section "${out}" 5)"
if [[ "${got}" == "${exp5}" ]]; then item_ok "第 5 题 总行数"
elif [[ -z "${got}" ]]; then item_bad "第 5 题没有输出" "TODO 5 还没写"
elif [[ "${got}" == *app.log* ]]; then item_bad "第 5 题输出带了文件名：「${got}」" "题目只要数字：用 README 里『wc -l < 文件』的写法"
else item_bad "第 5 题不对：期望 ${exp5}，实际 ${got}" "数的是整个文件的总行数（README『wc』一节）"
fi

got="$(section "${out}" 6)"
if [[ "${got}" == "${exp6}" ]]; then item_ok "第 6 题 不区分大小写搜 timeout"
elif [[ -z "${got}" ]]; then item_bad "第 6 题没有输出" "TODO 6 还没写；如果写了还是空，说明大小写没忽略"
elif [[ "$(line_count "${got}")" -lt 3 ]]; then item_bad "第 6 题只找到 $(line_count "${got}") 行，应该是 3 行" "Timeout、TIMEOUT 也要算：grep 加忽略大小写的参数"
else item_bad "第 6 题内容不对" "只要包含 timeout（任意大小写）的行，不要加行号"; show 期望 "${exp6}"; show 实际 "${got}"
fi
finish_exercise "练习 1" "ex1_view.sh"

# ============================ 练习 2 ============================
echo "-- 练习 2（ex2_fix.sh）--"
rc=0
out="$(bash ex2_fix.sh 2>&1)" || rc=$?

e1="$(awk '/WARN/' data/app.log)"
e2="$(awk 'NR > 1' data/users.csv)"
e4="$(awk '!/^#/ && !/^$/' data/app.conf)"

got="$(section "${out}" 1)"
if [[ "${got}" == "${e1}" ]]; then item_ok "BUG 1 已修好"
else item_bad "BUG 1 没修好" "grep 的格式是：grep '要找的内容' 文件 —— 模式在前，文件在后"; show 实际 "${got}"
fi

got="$(section "${out}" 2)"
if [[ "${got}" == "${e2}" ]]; then item_ok "BUG 2 已修好"
else item_bad "BUG 2 没修好（应输出 4 行数据，不含表头 username,team,role）" "要『从第 2 行开始一直到结尾』：tail -n 后面的数字前面加一个 +"; show 实际 "${got}"
fi

got="$(section "${out}" 3)"
if [[ "${got}" == "0" ]]; then item_ok "BUG 3 已修好"
elif [[ -z "${got}" ]]; then item_bad "BUG 3 没修好：第 3 段没输出，或脚本在前面就退出了" "grep 没匹配时退出码是 1，set -e 会让脚本退出；在命令后面加 || true（README『grep 的退出码』）"
elif [[ "$(line_count "${got}")" -gt 1 ]]; then item_bad "BUG 3 输出了多行：「$(printf '%s' "${got}" | tr '\n' ' ')」" "grep -c 自己已经打印了 0，不要再 || echo 0；用 || true 只负责把退出码变成 0"
else item_bad "BUG 3 输出是「${got}」，应该是 0" "这份日志里没有 FATAL"
fi

got="$(section "${out}" 4)"
if [[ "${got}" == "${e4}" ]]; then item_ok "BUG 4 已修好"
else item_bad "BUG 4 没修好" "只删『以 # 开头』的行：在 # 前面加行首锚点 ^；行尾带注释的 max_conn=200 要保留"; show 期望 "${e4}"; show 实际 "${got}"
fi

if [[ "${rc}" -ne 0 ]] || [[ "${out}" != *"--- end ---"* ]]; then
  item_bad "脚本没有正常跑完（退出码 ${rc}，没打印 --- end ---）" "找到上面第一个没修好的 BUG 先修；脚本是在那里退出的"
fi
finish_exercise "练习 2" "ex2_fix.sh"

# ============================ 练习 3 ============================
echo "-- 练习 3（ex3_triage.sh）--"

cat > "${WORKDIR}/warn.log" <<'EOF'
2026-12-16T01:00:00Z INFO [api] service starting version=1.4.3
2026-12-16T01:00:10Z WARN [db] slow query 900ms req=req-2001
2026-12-16T01:01:00Z ERROR [api] upstream 503 from inventory req=req-2002
2026-12-16T01:02:00Z WARN [cache] redis latency 250ms
2026-12-16T01:03:00Z INFO [api] GET /healthz 200 req=req-2003
EOF
cat > "${WORKDIR}/clean.log" <<'EOF'
2026-12-16T02:00:00Z INFO [api] service starting version=1.4.3
2026-12-16T02:00:05Z INFO [api] GET /healthz 200 req=req-3001
2026-12-16T02:01:00Z INFO [api] GET /users 200 req=req-3002
EOF

# 用法：run_case <说明> <日志路径> <期望退出码> <期望输出>
run_case() {
  local desc="$1" log="$2" want_rc="$3" want="$4"
  local rc=0 got first_diff
  got="$(LOG_FILE="${log}" bash ex3_triage.sh 2>&1)" || rc=$?

  if [[ "${got}" == "${want}" ]] && [[ "${rc}" -eq "${want_rc}" ]]; then
    item_ok "${desc}：输出和退出码 ${rc} 都对"
    return 0
  fi

  if [[ "${got}" == *TODO* ]] || [[ "${got}" == *": -1"* ]]; then
    item_bad "${desc}：还有 TODO 没填（输出里有 TODO 或 -1）" "按文件里 TODO 1–5 的顺序逐个填"
  elif [[ "${got}" != *"结论:"* ]] && [[ "${rc}" -ne 0 ]]; then
    item_bad "${desc}：脚本中途退出了（退出码 ${rc}），没走到『结论』" "多半是 grep 没匹配到、退出码 1 触发了 set -e：给 grep -c 加 || true"
  elif [[ "${got}" != *"结论:"* ]]; then
    item_bad "${desc}：没有打印『结论: ...』那一行" "TODO 5 还没写：用 if / elif / else 打印结论并 exit"
  elif [[ "${got%$'\n'*}" == "${want%$'\n'*}" ]]; then
    item_bad "${desc}：前 5 行全对，只有『结论』错了（应为「${want##*$'\n'}」，你是「${got##*$'\n'}」）" "if / elif 的顺序：先判断 >= 3（CRITICAL），再判断 >= 1（WARNING）；反过来的话 6 条 ERROR 会先命中 >= 1"
  elif [[ "${got}" != "${want}" ]]; then
    first_diff="$(diff <(printf '%s\n' "${want}") <(printf '%s\n' "${got}") | head -n 4 || true)"
    item_bad "${desc}：输出和期望不一致" "对照下面的 diff：< 开头是期望，> 开头是你的输出；数字不对就检查是不是写死了或数错了对象"
    printf '%s\n' "${first_diff}" | sed 's/^/        /'
  else
    item_bad "${desc}：输出对了，但退出码是 ${rc}，应该是 ${want_rc}" "OK→exit 0，WARNING→exit 1，CRITICAL→exit 2；if 判断要先判断 >= 3 再判断 >= 1"
  fi
}

want_main="== 日志摘要: data/app.log ==
总行数: 30
ERROR 行数: 6
WARN 行数: 5
最后一条 ERROR: 2026-12-15T09:16:20Z ERROR [disk] write failed: no space left on device
结论: CRITICAL"
run_case "用 data/app.log（6 条 ERROR）" "data/app.log" 2 "${want_main}"

want_warn="== 日志摘要: ${WORKDIR}/warn.log ==
总行数: 5
ERROR 行数: 1
WARN 行数: 2
最后一条 ERROR: 2026-12-16T01:01:00Z ERROR [api] upstream 503 from inventory req=req-2002
结论: WARNING"
run_case "隐藏日志 A（1 条 ERROR）" "${WORKDIR}/warn.log" 1 "${want_warn}"

want_clean="== 日志摘要: ${WORKDIR}/clean.log ==
总行数: 3
ERROR 行数: 0
WARN 行数: 0
最后一条 ERROR: 无
结论: OK"
run_case "隐藏日志 B（0 条 ERROR、0 条 WARN）" "${WORKDIR}/clean.log" 0 "${want_clean}"
finish_exercise "练习 3" "ex3_triage.sh"

# ============================ 汇总 ============================
echo "======================================"
echo "通过 ${PASS}/3"
if [[ "${FAIL}" -eq 0 ]]; then
  echo "全部通过。git add / commit / push 收工。"
  exit 0
fi
echo "还有 ${FAIL} 道没过：从上往下，按 → 后面的提示逐个改。"
exit 1
