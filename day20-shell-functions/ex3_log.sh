#!/usr/bin/env bash
# =====================================================================
# Day 20 练习 3：小实战——带参数解析的日志工具 log.sh（骨架 + TODO，手写约 12–15 行）
#
# 场景：几乎每个运维脚本都需要一个统一格式的日志函数，
#       而且脚本本身要能像正经命令一样接受 -h / -l / -m 这样的选项。
#
# 用法：
#   bash ex3_log.sh [-h] [-l LEVEL] -m MESSAGE
#
# 需求（check.sh 会逐条验证，错误消息的文字必须一字不差）：
#   1. -m MESSAGE  必填，日志内容。消息里的空格要原样保留（"a  b" 两个空格不能变成一个）。
#   2. -l LEVEL    可选，默认 INFO；只允许 INFO、WARN、ERROR 三种。
#                  其他值 → stderr 输出 "错误: 无效的级别: <LEVEL>"，退出码 2。
#   3. -h          把用法打印到 stdout，退出码 0。
#   4. 不认识的选项（如 -x）或选项缺参数（如只写 -m）
#                  → 用法打印到 stderr，退出码 2。
#   5. 没给 -m     → stderr 输出 "错误: 必须提供 -m MESSAGE"，退出码 2。
#   6. 选项之后还有多余参数（如 -m hi extra）
#                  → stderr 输出 "错误: 多余参数: <多余参数>"，退出码 2。
#   7. 输出格式 "[LEVEL] MESSAGE"：
#        INFO、WARN 打到 stdout；ERROR 打到 stderr。正常输出时退出码 0。
#
# 例：
#   bash ex3_log.sh -m "部署开始"            → stdout: [INFO] 部署开始
#   bash ex3_log.sh -l WARN -m "磁盘 85%"    → stdout: [WARN] 磁盘 85%
#   bash ex3_log.sh -l ERROR -m "服务挂了"   → stderr: [ERROR] 服务挂了
# =====================================================================
set -euo pipefail

# 用法说明（已写好，照抄即可）
usage() {
  echo "用法: $0 [-h] [-l LEVEL] -m MESSAGE"
  echo "  -l LEVEL    日志级别：INFO | WARN | ERROR（默认 INFO）"
  echo "  -m MESSAGE  日志内容（必填）"
  echo "  -h          显示本帮助"
}

# TODO A：log 函数。调用方式：log LEVEL MESSAGE
#   - 用 local 把 $1、$2 存成 level、message 两个局部变量
#   - level 是 ERROR → 把 "[ERROR] 消息" 打到 stderr
#   - 否则 → 把 "[LEVEL] 消息" 打到 stdout
#   （约 7 行，用 if/else）
log() {
    local level="$1"
  local message="$2"
  if [[ $level == "ERROR" ]]; then
      echo "[${level}] ${message}" >&2
  else
      echo "[${level}] ${message}"
  fi
}

main() {
  local level="INFO"
  local message=""
  local opt

  # getopts 循环（结构已给好）
  # "hl:m:" 的意思：-h 不带值；-l 和 -m 后面必须跟一个值（冒号表示「要带值」）
  while getopts "hl:m:" opt; do
    case "${opt}" in
      h)
        usage
        exit 0
        ;;
      l)
        # TODO B：把 -l 后面的值存进 level（1 行，提示：OPTARG）
        level="${OPTARG}"
        ;;
      m)
        # TODO C：把 -m 后面的值存进 message（1 行）
        message="${OPTARG}"
        ;;
      *)
        # TODO D：不认识的选项 / 缺参数：用法打到 stderr，退出码 2（2 行）
        usage >&2
        exit 2
        ;;
    esac
  done

  # 丢掉已经被 getopts 处理过的选项，剩下的就是「多余参数」（照抄即可，README 有讲）
  shift $((OPTIND - 1))

  # TODO E：如果还剩参数（$# 大于 0）→ stderr 输出 "错误: 多余参数: <全部剩余参数>"，退出码 2
  #   提示：把全部剩余参数拼成一个字符串用 "$*"
  if [[ $# -gt 0 ]]; then
    echo "错误: 多余参数: $*" >&2
    exit 2
  fi

  # TODO F：如果 message 是空字符串 → stderr 输出 "错误: 必须提供 -m MESSAGE"，退出码 2
  if [[ "${message}" == "" ]]; then
    echo "错误: 必须提供 -m MESSAGE" >&2
    exit 2
  fi
  # TODO G：检查 level 只能是 INFO / WARN / ERROR，否则
  #   stderr 输出 "错误: 无效的级别: <level>"，退出码 2
  #   提示：用今天学的 case 最干净
  case "${level}" in
    INFO)
      ;;
    WARN)
      ;;
    ERROR)
      ;;
    *)
      echo "错误: 无效的级别: ${level}" >&2
      exit 2
      ;;
  esac

  log "${level}" "${message}"
}

main "$@"
