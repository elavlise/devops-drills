#!/usr/bin/env bash
# =====================================================================
# 练习 2（改错）：部署参数守卫
#
# 场景：CI 流水线在真正部署之前先跑这个脚本，参数不合法就让流水线失败。
#
# 用法:   bash ex2_deploy_guard.sh <环境> <副本数>
#
# 正确的行为（check.sh 会逐条验证）：
#   - 参数个数不是 2                → stderr 打印用法，退出码 2
#   - 环境不是 dev/staging/prod     → stderr "ERROR: 未知环境 <环境>"，退出码 1
#   - 副本数 < 1                    → stderr "ERROR: 副本数必须 >= 1"，退出码 1
#   - 副本数 > 10                   → stderr "ERROR: 副本数不能超过 10"，退出码 1
#   - prod 环境且副本数 < 2         → stderr "ERROR: prod 环境至少需要 2 个副本"，退出码 1
#   - 全部通过                      → stdout "OK: 部署 <环境>，副本数 <副本数>"，退出码 0
#
# 文件里一共 4 处 BUG，每处上方都有 "# BUG n" 注释标出位置和错误类型。
# 只改 BUG 所在的那一行，别的代码是对的（尤其是 case 那一段，拿来学习用）。
# 改完后删掉 "# BUG n" 那行注释（不删也不扣分）。
# =====================================================================
set -euo pipefail

# BUG 1（退出码用错）：用法错误应该让调用方知道「失败了」，而且约定用 2
if [[ $# -ne 2 ]]; then
  echo "用法: $0 <dev|staging|prod> <副本数>" >&2
  exit 2
fi

env_name="$1"
replicas="$2"

# 环境名必须是 dev / staging / prod 之一（这段是正确的 case 写法）
case "$env_name" in
  dev | staging | prod)
    # 合法，什么都不做，继续往下走
    ;;
  *)
    echo "ERROR: 未知环境 ${env_name}" >&2
    exit 1
    ;;
esac

# BUG 2（语法错误：空格）：bash 连这一行都解析不了，整个文件跑不起来
if [[ "$replicas" -lt 1 ]]; then
  echo "ERROR: 副本数必须 >= 1" >&2
  exit 1
fi

# BUG 3（比较运算符用错）：试试 "staging 9"，会被误判成超过 10
if [[ "$replicas" -gt 10 ]]; then
  echo "ERROR: 副本数不能超过 10" >&2
  exit 1
fi

# BUG 4（逻辑运算符用错）：试试 "dev 1"，dev 环境被错误地拦下了
if [[ "$env_name" == "prod" && "$replicas" -lt 2 ]]; then
  echo "ERROR: prod 环境至少需要 2 个副本" >&2
  exit 1
fi

echo "OK: 部署 ${env_name}，副本数 ${replicas}"
