# Day 5 参考答案（全部 ✓ 之后再看）

---

## 练习 1：ex1_inventory.ini

```ini
[local]
localhost ansible_connection=local ansible_python_interpreter="{{ ansible_playbook_python }}"

[web]
web1 ansible_host=127.0.0.1 ansible_connection=local ansible_python_interpreter="{{ ansible_playbook_python }}"
```

为什么这样写：

- `web1` 是**别名**，`ansible_host=127.0.0.1` 是**真实地址**。生产里几乎都这样写：输出里看到的是有意义的名字（`web1`、`db-prod-02`），连接用的是 IP。IP 换了只改一个变量，所有 playbook、日志里的主机名都不用动。
- `ansible_connection=local`：今天不走 SSH。默认值是 `ssh`，不写的话 Ansible 会尝试 `ssh 127.0.0.1`，你的 Mac 没开远程登录就会 UNREACHABLE。
- `ansible_python_interpreter="{{ ansible_playbook_python }}"`：在 macOS 上直接用 brew 装的 Ansible 自己的 Python，避免 interpreter discovery 找到 `/usr/bin/python3`（苹果占位程序）。外层的双引号是必须的，否则 INI 解析会在 `{{` 和空格处出问题。

**能跑但不规范的写法**：

- 两台机器各写一遍相同的变量——今天可以接受，因为还没学分组变量。下节课会学 `[all:vars]` 和 `group_vars/`，到时把公共变量提出去，一处修改全局生效：
  ```ini
  [all:vars]
  ansible_connection=local
  ansible_python_interpreter="{{ ansible_playbook_python }}"
  ```
- 直接写 `127.0.0.1 ansible_connection=local`，不用别名：能跑，但输出里全是 IP，主机一多完全没法读；IP 变了还要改所有引用它的地方。
- 不写 `ansible_python_interpreter`：多数时候也能跑，代价是每次一堆 `[WARNING]: Platform darwin on host ... is using the discovered Python interpreter`，而且 Python 升级后可能突然换了解释器、模块报错。警告不是装饰，**养成零警告的习惯**。

---

## 练习 2：ex2_adhoc.sh

```bash
#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INVENTORY="${SCRIPT_DIR}/ex1_inventory.ini"
OUT_DIR="${SCRIPT_DIR}/out/ex2"

echo "== 第 1 步：ping 所有主机 =="
ansible all -i "$INVENTORY" -m ansible.builtin.ping

echo "== 第 2 步：在 local 组上执行 uname -s =="
ansible local -i "$INVENTORY" -m ansible.builtin.command -a "uname -s"

echo "== 第 3 步：在 local 组上创建目录 ${OUT_DIR}，权限 0755 =="
ansible local -i "$INVENTORY" -m ansible.builtin.file \
  -a "path='${OUT_DIR}' state=directory mode=0755"

echo "== 第 4 步：在 local 组上写文件 ${OUT_DIR}/hello.txt =="
ansible local -i "$INVENTORY" -m ansible.builtin.copy \
  -a "dest='${OUT_DIR}/hello.txt' content='hello ansible' mode=0644"
```

为什么这样写：

- `-i "$INVENTORY"`：变量加双引号，路径里有空格也不会被 bash 拆成两个参数。
- `-a "path='${OUT_DIR}' ..."`：外层双引号让 bash 展开 `${OUT_DIR}`；内层单引号是给 **Ansible** 看的，告诉它这是一个完整的值。两层引号各管各的。
- 第 3、4 步用 `file` / `copy`：它们会先**比较现状和目标**，一样就不动、报 SUCCESS。这是第二次运行没有 CHANGED 的原因。
- `mode=0755` 写全 4 位带前导 0：明确是八进制。在 YAML 里（第 3 课起）还必须加引号写成 `mode: "0755"`，否则 `0755` 会被 YAML 当成整数 493，或者 `755` 被当成十进制 755，权限全错。现在就养成「权限写 4 位」的习惯。
- 第 2~4 步用 `local` 而不是 `all`：`localhost` 和 `web1` 其实都是你这台 Mac。如果对 `all` 写同一个文件，两个进程会同时写，属于竞争条件——真实环境里对应的就是「本该只改一组机器，结果改到了全部」，这是变更事故的经典来源。**永远用最小的主机范围。**

**能跑但不规范的写法**：

```bash
ansible local -i "$INVENTORY" -m ansible.builtin.shell \
  -a "mkdir -p '${OUT_DIR}' && printf 'hello ansible' > '${OUT_DIR}/hello.txt'"
```

代价：每次都报 CHANGED，你永远不知道这次到底有没有真的改东西；不管权限（取决于远端的 umask）；`--check` 预演模式（第 12 课）对 shell 模块无效。用 Ansible 写 shell 脚本，等于花钱买了车却推着走。

还有一种：`-m ping`、`-m copy` 短名。现在能跑，代价是装了其他 collection 后可能解析到同名模块，ansible-lint 会报 `fqcn[action-core]`。

---

## 练习 3：ex3_maintenance.sh

```bash
#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INVENTORY="${SCRIPT_DIR}/ex1_inventory.ini"
WWW_DIR="${SCRIPT_DIR}/out/www"
PAGE="${WWW_DIR}/maintenance.html"
TARGET="web"

usage() {
  printf '用法: %s on|off\n' "$(basename "$0")" >&2
}

precheck() {
  if ! ansible "$TARGET" -i "$INVENTORY" -m ansible.builtin.ping; then
    printf '错误：%s 组有主机不可达或无法执行模块，已中止，没有做任何改动\n' "$TARGET" >&2
    exit 1
  fi
}

if [[ $# -ne 1 ]]; then
  usage
  exit 2
fi

case "$1" in
  on)
    precheck
    ansible "$TARGET" -i "$INVENTORY" -m ansible.builtin.file \
      -a "path='${WWW_DIR}' state=directory mode=0755"
    ansible "$TARGET" -i "$INVENTORY" -m ansible.builtin.copy \
      -a "dest='${PAGE}' content='<h1>Under maintenance</h1>' mode=0644"
    ;;
  off)
    precheck
    ansible "$TARGET" -i "$INVENTORY" -m ansible.builtin.file \
      -a "path='${PAGE}' state=absent"
    ;;
  *)
    usage
    exit 2
    ;;
esac
```

为什么这样写：

- **先校验参数，再连机器**：参数错了是使用者的问题，应该立刻失败（快速失败，fail fast），不应该先花几秒去 ping 一批机器。所以 `precheck` 放在 `case` 的分支里，而不是 `case` 前面。
- **退出码有含义**：`2` = 用法错误（这是 Unix 惯例，`grep`、`bash` 自己都这么用），`1` = 运行时错误。调用你脚本的 CI 或别的脚本可以靠退出码区分「我调错了」和「目标机器有问题」。
- **错误信息打到标准错误 `>&2`**：标准输出留给正常结果，方便别人 `| grep`；错误信息不会混进去。
- **`TARGET="web"` 放成变量**：主机范围只在一处定义，以后改成 `web:&prod` 之类的模式只改一行。
- **`state=absent`**：描述「我要这个文件不存在」，而不是「执行删除」。文件已经不在了也是成功（SUCCESS），所以 `off` 可以放心跑无数次。对比 `rm` 一个不存在的文件会报错。
- **`precheck` 用 `if ! ansible ...`**：`set -e` 也会让脚本在 ping 失败时退出，但退出码是 ansible 的（通常 2 或 4），而且没有人类能读懂的说明。显式处理 = 可控的退出码 + 清楚的原因。

**能跑但不规范的写法**：

- 不做参数校验，`case` 里没有 `*)` 分支：`bash ex3_maintenance.sh of`（手滑）会什么都不做然后 `exit 0`——发布流程以为维护页已经撤掉，其实还挂着。**静默成功比报错危险得多。**
- 不先 ping 直接 `copy`：单台机器时没区别；多台时会出现「一半机器改了、另一半不可达」的半成品状态。先确认全部可达再动手，能把这种情况挡在前面（当然不能 100% 避免，真正的方案是第 3 课起 playbook 的 `any_errors_fatal` 和 `serial`）。
- 用 `-m ansible.builtin.shell -a "rm -f ..."`：能删，但永远 CHANGED，你的发布记录里看不出这次到底有没有真的撤掉页面。

---

## 面试题

### Q1：都说 Ansible 是 agentless 的，这是什么意思？被管节点最少需要什么？

参考答案：

agentless 指被管节点上**不需要安装和常驻任何 Ansible 专用的代理进程**。Ansible 在控制节点上运行，每次执行时通过 SSH（Windows 用 WinRM / SSH）连上去，把模块代码临时拷过去执行，拿回 JSON 结果后删除临时文件。

被管节点最少需要两样：
1. **能被连接**：Linux 上是 SSH 服务 + 一个能登录的用户（通常配合密钥）；需要改系统文件时还要有 sudo 权限（配合 `become`）。
2. **Python**：绝大多数模块是 Python 写的，要在目标机上运行。例外是 `raw` 模块，它直接通过 SSH 执行命令、不需要 Python，所以常用来给一台全新的、没有 Python 的机器先装上 Python。

加分点：对比 Puppet / Chef / SaltStack（默认模式）这类 agent 架构——agent 要装、要升级、要监控、要开端口，机器多了本身就是运维负担；Ansible 的代价是每次执行都要建立 SSH 连接，大规模时速度较慢（可以用 SSH pipelining、ControlPersist、调大 forks 优化）。

### Q2：command 模块和 shell 模块有什么区别？为什么推荐优先用专用模块？

参考答案：

- `command` 直接执行程序，**不经过 shell**，所以不支持管道 `|`、重定向 `>`、`&&`、通配符展开、环境变量如 `$HOME`。正因为不经过 shell，它不会被 shell 注入。
- `shell` 通过 `/bin/sh` 执行，支持所有 shell 语法，但如果参数里拼接了外部输入，有命令注入的风险。
- 原则：能用专用模块（`file`、`copy`、`package`、`service`、`user`…）就用专用模块；没有专用模块时用 `command`；只有确实需要 shell 特性时才用 `shell`。

为什么优先专用模块：**幂等性和可观测性**。专用模块会先检查当前状态，已符合就不改、报告 ok；`command`/`shell` 不知道命令做了什么，每次都报 changed，导致你无法从结果判断这次到底有没有改动，`--check` 预演也不起作用。不得不用 `command` 时，至少要配合 `creates=` / `removes=` 参数或 `changed_when:`（第 4 课）让它变得可判断。
