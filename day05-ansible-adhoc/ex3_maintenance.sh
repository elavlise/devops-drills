#!/usr/bin/env bash
# 练习 3：维护页开关（小实战）
#
# 场景：发版前要给 web 服务器挂上「维护中」页面，发版后撤掉。
# 你要写一个脚本，只用 ad-hoc 命令完成，并且可以放心地重复执行。
#
# 用法：
#   bash ex3_maintenance.sh on     上线维护页
#   bash ex3_maintenance.sh off    下线维护页
#
# 需求（check.sh 会逐条验证）：
#
#  1. 参数处理
#     - 必须恰好 1 个参数，且只能是 on 或 off
#     - 参数个数不对、或者参数不是 on/off：
#         往「标准错误」打印一行用法说明，里面要包含 "用法"，然后以退出码 2 退出
#
#  2. 作用范围
#     - 所有 ansible 命令只能作用于 web 组（不准碰 localhost）
#     - 使用练习 1 的 inventory
#
#  3. 先检查再动手
#     - on 和 off 都要先对 web 组跑 ping
#     - ping 失败时：往标准错误打印一句说明（自己写），以退出码 1 退出
#
#  4. on 要做的事
#     - 确保目录 ${WWW_DIR} 存在，权限 0755
#     - 确保文件 ${PAGE} 存在，内容正好是：<h1>Under maintenance</h1>   （不需要末尾换行）
#       权限 0644
#
#  5. off 要做的事
#     - 确保文件 ${PAGE} 不存在（目录保留）
#
#  6. 幂等
#     - 连续跑两次 on，第二次输出里不能出现 CHANGED
#     - 连续跑两次 off，第二次输出里不能出现 CHANGED
#     - 所以：不准用 command / shell / raw 模块，模块一律写 FQCN
#
# 提示：
#   - 删除文件用哪个模块的哪个 state？README 第 4 节例 3 最后一行。
#   - 用法说明写成一个函数 usage()，打印到 >&2，两个地方都能调用。
#   - 先把参数校验完，再去连机器。参数错了就不该浪费时间去 ping。
#   - ping 检查也写成一个函数，on 和 off 分支里各调一次。
#   - 根据 on/off 分支，用 case 语句最清晰。

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INVENTORY="${SCRIPT_DIR}/ex1_inventory.ini"
WWW_DIR="${SCRIPT_DIR}/out/www"
PAGE="${WWW_DIR}/maintenance.html"

# TODO: 写 usage 函数（打印到标准错误，包含 "用法"）
usage() {
    echo "用法: ex3_maintenance.sh on|off" >&2
}

# TODO: 写 precheck 函数：对 web 组 ping，失败就往标准错误说明原因并 exit 1
precheck() {
    if ! ansible web -i "${INVENTORY}" -m ansible.builtin.ping ; then
        echo "cannot reach" >&2
        exit 1
    fi
}

# TODO: 检查参数个数，不是 1 个就 usage 并 exit 2
if [[ $# -ne 1 ]]; then
    usage
    exit 2
fi

# TODO: 用 case 处理 on / off / 其他（其他 → usage 并 exit 2）
case "$1" in
    on)
      precheck
      ansible web -i "$INVENTORY" -m ansible.builtin.file -a "path='${WWW_DIR}' state=directory mode=0755"
      ansible web -i "${INVENTORY}" -m ansible.builtin.copy -a "dest='${PAGE}' content='<h1>Under maintenance</h1>' mode=0644"
      ;;
    off)
        precheck
        ansible web -i "$INVENTORY" -m ansible.builtin.file -a "path='${PAGE}' state=absent"
        ;;
*)
    usage
    exit 2
    ;;
esac
