#!/usr/bin/env bash
# 练习 2：ad-hoc 四件套（基础）
#
# 这个脚本按顺序执行 4 条 ad-hoc 命令，全部使用练习 1 写好的 inventory。
# 下面的变量已经帮你准备好，直接用，不要改：
#   INVENTORY  练习 1 的 inventory 文件的绝对路径
#   OUT_DIR    本题要创建的目录的绝对路径
#
# 硬性要求（check.sh 会逐条检查）：
#   - 所有模块必须写 FQCN（例如 ansible.builtin.ping），不准写短名 ping
#   - 每条命令都必须用 -i "$INVENTORY"
#   - 第 2、3、4 步只能作用于 local 组，不准碰 web1
#   - 第 3、4 步必须用专用模块，不准用 command/shell 代替
#   - 整个脚本连续跑两次，第二次时第 3、4 步必须是 SUCCESS（没有改动）
#
# 运行：bash ex2_adhoc.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INVENTORY="${SCRIPT_DIR}/ex1_inventory.ini"
OUT_DIR="${SCRIPT_DIR}/out/ex2"

echo "== 第 1 步：ping 所有主机 =="
# TODO: 用 ping 模块，对 all 执行
ansible all -i "$INVENTORY" -m ansible.builtin.ping

echo "== 第 2 步：在 local 组上执行 uname -s =="
# TODO: 用 command 模块，参数是 uname -s
ansible local -i "$INVENTORY" -m ansible.builtin.command -a "uname -s"

echo "== 第 3 步：在 local 组上创建目录 ${OUT_DIR}，权限 0755 =="
# TODO: 用 file 模块。提示：path= state= mode=，路径用单引号包住
ansible local -i "$INVENTORY" -m ansible.builtin.file -a "path='${OUT_DIR}' state=directory mode=0755"

echo "== 第 4 步：在 local 组上写文件 ${OUT_DIR}/hello.txt =="
# 文件内容正好是：hello ansible     （不需要末尾换行）
# 文件权限：0644
# TODO: 用 copy 模块。提示：dest= content= mode=
ansible local -i "$INVENTORY" -m ansible.builtin.copy -a "dest='${OUT_DIR}/hello.txt' content='hello ansible' mode=0644"
