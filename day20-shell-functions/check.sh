#!/usr/bin/env bash
# Day 20 自动检查：bash check.sh
# 兼容 macOS 自带 bash 3.2
set -euo pipefail

cd "$(dirname "$0")"

if ! command -v shellcheck >/dev/null 2>&1; then
  echo "✗ 没找到 shellcheck。请先安装：brew install shellcheck" >&2
  exit 1
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

OUT=""
ERR=""
RC=0
FAILS=0     # 当前这道题的失败条数
PASSED=0    # 通过的题数

# 运行脚本，结果放进 OUT / ERR / RC
run_script() {
  local script="$1"
  shift
  set +e
  bash "${script}" "$@" >"${TMP_DIR}/out" 2>"${TMP_DIR}/err"
  RC=$?
  set -e
  OUT="$(cat "${TMP_DIR}/out")"
  ERR="$(cat "${TMP_DIR}/err")"
}

fail() {
  echo "    ✗ $1"
  FAILS=$((FAILS + 1))
}

# 语法 + shellcheck；不通过就不再往下测（返回 1）
static_check() {
  local file="$1"
  if ! bash -n "${file}" 2>"${TMP_DIR}/syntax"; then
    fail "${file} 有语法错误（bash -n 报错），先修语法："
    sed 's/^/        /' "${TMP_DIR}/syntax"
    return 1
  fi
  if ! shellcheck "${file}" >"${TMP_DIR}/sc" 2>&1; then
    fail "${file} 没通过 shellcheck（要求零警告），按下面的提示改（SCxxxx 编号可以搜 shellcheck wiki）："
    sed 's/^/        /' "${TMP_DIR}/sc"
    return 1
  fi
  return 0
}

report() {
  local name="$1"
  if [[ "${FAILS}" -eq 0 ]]; then
    echo "  ✓ ${name} 通过"
    PASSED=$((PASSED + 1))
  else
    echo "  ✗ ${name} 未通过（${FAILS} 条问题，见上）"
  fi
  FAILS=0
}

# ---------------------------------------------------------------
echo "== 练习 1：ex1_functions.sh =="
if static_check ex1_functions.sh; then
  if ! grep -Eq '^[[:space:]]*local[[:space:]]+name=' ex1_functions.sh; then
    fail "TODO 1：greet 里要用 local 声明 name（写成 local name=\"\$1\"）"
  fi

  run_script ex1_functions.sh
  expected="$(printf '%s\n' 'Hello, DevOps!' '收到 3 个参数' '收到 0 个参数' 'app.log 是日志文件' 'app.txt 不是日志文件' '完成')"
  if [[ "${RC}" -ne 0 ]]; then
    fail "不带参数运行时退出码应为 0，实际是 ${RC}。stderr：${ERR}"
  fi
  if [[ "${OUT}" != "${expected}" ]]; then
    fail "不带参数运行时 stdout 不对。"
    echo "        期望："; printf '%s\n' "${expected}" | sed 's/^/          /'
    echo "        实际："; printf '%s\n' "${OUT}" | sed 's/^/          /'
    if [[ "${OUT}" != *"收到 3 个参数"* ]]; then
      echo "        → TODO 2：count_args 要输出 \"收到 \$# 个参数\""
    fi
    if [[ "${OUT}" != *"app.log 是日志文件"* ]]; then
      echo "        → TODO 3：is_log_file 对 app.log 应返回 0。用 [[ \"\$file\" == *.log ]] 替换掉 return 1，注意 *.log 不要加引号"
    fi
  fi

  run_script ex1_functions.sh "磁盘满了"
  if [[ "${RC}" -ne 1 ]]; then
    fail "TODO 4：die 之后脚本应以退出码 1 结束，实际退出码 ${RC}（是不是漏了 exit 1？）"
  fi
  if [[ -n "${OUT}" ]]; then
    fail "TODO 4：die 的消息不能出现在 stdout，也不能让脚本继续往下跑。stdout 实际有：${OUT}"
  fi
  if [[ "${ERR}" != "错误: 磁盘满了" ]]; then
    fail "TODO 4：stderr 应该恰好是「错误: 磁盘满了」，实际是「${ERR}」（用 echo \"错误: \$1\" >&2）"
  fi
fi
report "练习 1"

# ---------------------------------------------------------------
echo "== 练习 2：ex2_fix_me.sh =="
if static_check ex2_fix_me.sh; then
  run_script ex2_fix_me.sh "hello world" foo
  expected="$(printf '%s\n' '第 1 个参数: hello world' '第 2 个参数: foo' '临时计数从 0 开始' 'Hi, Bob' 'total = 10')"
  if [[ "${RC}" -ne 0 ]]; then
    fail "退出码应为 0，实际是 ${RC}。stderr：${ERR}"
    if [[ "${ERR}" == *"print_args"* ]]; then
      echo "        → BUG 1：函数必须先定义、后调用。把 print_args \"\$@\" 挪到标 ↓ 的位置"
    fi
    if [[ "${ERR}" == *"Bob"* || "${ERR}" == *"msg"* ]]; then
      echo "        → BUG 4：想拿到函数的输出要用命令替换：msg=\"\$(make_greeting \"Bob\")\""
    fi
  fi
  if [[ "${OUT}" != "${expected}" ]]; then
    fail "stdout 不对。"
    echo "        期望："; printf '%s\n' "${expected}" | sed 's/^/          /'
    echo "        实际："; printf '%s\n' "${OUT}" | sed 's/^/          /'
    if [[ "${OUT}" == *"第 1 个参数: hello"$'\n'* ]]; then
      echo "        → BUG 2：\"hello world\" 被拆成两个了，\$@ 要加双引号：\"\$@\""
    fi
    if [[ "${OUT}" == *"total = 0"* ]]; then
      echo "        → BUG 3：show_temp 改掉了全局 total，函数里的临时变量要用 local"
    fi
  fi
fi
report "练习 2"

# ---------------------------------------------------------------
echo "== 练习 3：ex3_log.sh =="
if static_check ex3_log.sh; then
  if ! grep -q 'getopts' ex3_log.sh; then
    fail "必须用 getopts 解析选项"
  fi
  if ! grep -Eq '^[[:space:]]*local[[:space:]]+(level|message)="?\$\{?[12]' ex3_log.sh; then
    fail "TODO A：log 函数里要用 local 把 \$1 / \$2 存成局部变量（例如 local level=\"\$1\"）"
  fi

  # 例 1：默认 INFO
  run_script ex3_log.sh -m "部署开始"
  if [[ "${RC}" -ne 0 || "${OUT}" != "[INFO] 部署开始" || -n "${ERR}" ]]; then
    fail "需求 2/7：-m \"部署开始\" 应在 stdout 输出「[INFO] 部署开始」、退出码 0。实际 stdout「${OUT}」stderr「${ERR}」退出码 ${RC}（检查 TODO A/C 和 level 默认值）"
  fi

  # 例 2：WARN
  run_script ex3_log.sh -l WARN -m "磁盘 85%"
  if [[ "${RC}" -ne 0 || "${OUT}" != "[WARN] 磁盘 85%" ]]; then
    fail "需求 2/7：-l WARN -m \"磁盘 85%\" 应在 stdout 输出「[WARN] 磁盘 85%」。实际 stdout「${OUT}」stderr「${ERR}」退出码 ${RC}（检查 TODO B：level=\"\${OPTARG}\"）"
  fi

  # 例 3：ERROR 走 stderr
  run_script ex3_log.sh -l ERROR -m "服务挂了"
  if [[ "${RC}" -ne 0 || -n "${OUT}" || "${ERR}" != "[ERROR] 服务挂了" ]]; then
    fail "需求 7：ERROR 级别要打到 stderr 且 stdout 为空、退出码 0。实际 stdout「${OUT}」stderr「${ERR}」退出码 ${RC}（TODO A 里 ERROR 分支用 >&2）"
  fi

  # 空格保留
  run_script ex3_log.sh -m "a  b"
  if [[ "${OUT}" != "[INFO] a  b" ]]; then
    fail "需求 1：消息里的两个空格被吃掉了。实际「${OUT}」。所有变量展开都要加双引号（\"\${message}\"）"
  fi

  # -h
  run_script ex3_log.sh -h
  if [[ "${RC}" -ne 0 || "${OUT}" != *"用法"* ]]; then
    fail "需求 3：-h 应在 stdout 打印用法、退出码 0。实际退出码 ${RC}"
  fi

  # 无效级别
  run_script ex3_log.sh -l DEBUG -m x
  if [[ "${RC}" -ne 2 || "${ERR}" != *"错误: 无效的级别: DEBUG"* || -n "${OUT}" ]]; then
    fail "需求 2：-l DEBUG 应 stderr 输出「错误: 无效的级别: DEBUG」、退出码 2、stdout 为空。实际 stdout「${OUT}」stderr「${ERR}」退出码 ${RC}（TODO G）"
  fi

  # 缺 -m
  run_script ex3_log.sh
  if [[ "${RC}" -ne 2 || "${ERR}" != *"错误: 必须提供 -m MESSAGE"* ]]; then
    fail "需求 5：不给 -m 应 stderr 输出「错误: 必须提供 -m MESSAGE」、退出码 2。实际 stderr「${ERR}」退出码 ${RC}（TODO F：[[ -z \"\${message}\" ]]）"
  fi

  # 未知选项
  run_script ex3_log.sh -x
  if [[ "${RC}" -ne 2 || "${ERR}" != *"用法"* || -n "${OUT}" ]]; then
    fail "需求 4：未知选项 -x 应把用法打到 stderr（stdout 为空）、退出码 2。实际 stdout「${OUT}」退出码 ${RC}（TODO D：usage >&2 再 exit 2）"
  fi

  # 缺参数
  run_script ex3_log.sh -m
  if [[ "${RC}" -ne 2 || "${ERR}" != *"用法"* ]]; then
    fail "需求 4：只写 -m 不给值，应把用法打到 stderr、退出码 2。实际退出码 ${RC}"
  fi

  # 多余参数
  run_script ex3_log.sh -m hi extra more
  if [[ "${RC}" -ne 2 || "${ERR}" != *"错误: 多余参数: extra more"* || -n "${OUT}" ]]; then
    fail "需求 6：-m hi extra more 应 stderr 输出「错误: 多余参数: extra more」、退出码 2、stdout 为空。实际 stdout「${OUT}」stderr「${ERR}」退出码 ${RC}（TODO E，要写在 log 调用之前）"
  fi
fi
report "练习 3"

echo
echo "结果：${PASSED}/3 通过"
if [[ "${PASSED}" -eq 3 ]]; then
  echo "全部通过。git add . && git commit -m \"day20 shell functions and getopts\" && git push"
  exit 0
fi
exit 1
