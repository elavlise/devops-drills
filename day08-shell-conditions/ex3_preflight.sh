#!/usr/bin/env bash
# =====================================================================
# 练习 3（骨架）：部署前预检脚本
#
# 场景：上线前先检查应用目录是否齐全。和练习 2 不同，这里要「把所有检查
# 都跑完」再汇总，一次告诉运维所有问题，而不是遇到第一个问题就退出。
#
# 用法:   bash ex3_preflight.sh <应用目录>
#
# 要求的行为（输出文字必须一字不差，check.sh 会逐条验证）：
#   1. 参数个数不是 1   → stderr 打印用法，退出码 2                （已写好）
#   2. 应用目录不存在   → stderr 打印 "FAIL: 目录不存在: <应用目录>"，退出码 1（立即退出）
#   3. <应用目录>/app.conf 存在且非空
#        通过 → stdout "PASS: app.conf"
#        失败 → stdout "FAIL: app.conf 不存在或为空"，并把 ok 设成 false
#   4. <应用目录>/run.sh 存在且可执行
#        通过 → stdout "PASS: run.sh 可执行"
#        失败 → stdout "FAIL: run.sh 不存在或不可执行"，并把 ok 设成 false
#   5. 系统里有 tar 命令                                            （已写好，照着它的样子写 3、4）
#   6. 汇总：ok 还是 true  → stdout "预检通过"，退出码 0
#            否则          → stdout "预检失败"，退出码 1
#
# 你要手写的部分大约 15 行，写在每个 TODO 下面。
# =====================================================================
set -euo pipefail

# ---- 第 1 步：参数检查（已写好）----
if [[ $# -ne 1 ]]; then
  echo "用法: $0 <应用目录>" >&2
  exit 2
fi

app_dir="$1"

# ---- 第 2 步：应用目录必须存在，否则立即失败 ----
# TODO: 用 [[ ]] 判断「不是目录」，成立时打印到 stderr 并 exit 1
if [[ ! -d $app_dir ]]; then
    echo "FAIL: 目录不存在: ${app_dir}" >&2
    exit 1
fi

# 走到这里说明目录存在。ok 用来记录「到目前为止是否全部通过」
ok=true

# ---- 第 3 步：app.conf 存在且非空 ----
# TODO: 路径写成 "${app_dir}/app.conf"；if / else 两个分支都要写
if [[ -s "${app_dir}/app.conf" ]]; then
    echo "PASS: app.conf"
else
    echo "FAIL: app.conf 不存在或为空"
    ok=false
fi


# ---- 第 4 步：run.sh 存在且可执行 ----
# TODO: 路径写成 "${app_dir}/run.sh"；if / else 两个分支都要写
if [[ -x "${app_dir}/run.sh" ]]; then
    echo "PASS: run.sh 可执行"
else
    echo "FAIL: run.sh 不存在或不可执行"
    ok=false
fi

# ---- 第 5 步（示范，已写好）：tar 已安装 ----
# command -v 找到命令时退出码为 0，找不到为非 0；if 直接判断它的退出码。
# ">/dev/null 2>&1" 意思是把它自己的输出丢掉，照抄即可，Linux 第 4 课详讲。
if command -v tar >/dev/null 2>&1; then
  echo "PASS: 找到 tar"
else
  echo "FAIL: 没找到 tar"
  ok=false
fi

# ---- 第 6 步：汇总 ----
# TODO: 用字符串比较判断 ok 是不是 true，打印对应文字并用正确的退出码退出
case $ok in
    true)
      echo "预检通过"
      exit 0
      ;;
    *)
      echo "预检失败"
      exit 1
      ;;
esac
