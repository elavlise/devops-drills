# Day 5/90 · Ansible 第 1/15 课 · 概念、inventory、ad-hoc 命令

预计用时：30–45 分钟（第一次装 Ansible 另加 5 分钟）

---

## 一、为什么要学

你手上有 30 台 Linux 机器，安全团队下午说：「所有机器上 `/etc/motd` 要加一行合规声明，`/opt/app/tmp` 目录权限统一改成 0750，今天下班前搞定。」
一台台 SSH 上去改，30 台 × 2 分钟 = 1 小时，还一定会漏一台、错一台。
用 Ansible，一条命令对一组机器同时执行，改完再跑一遍确认「全部 ok、没有 changed」——这就是 Cloud DevOps 岗位每天都在干的「配置管理」。
今天只学最底层的三件事：**Ansible 怎么工作、它怎么知道要管哪些机器（inventory）、怎么用一条命令对一批机器干活（ad-hoc）**。后面 14 课的 playbook、role 全部建立在这三件事上。

---

## 二、知识点详解

### 1. Ansible 是什么、怎么工作

先记住四个名词：

| 名词 | 意思 |
|---|---|
| 控制节点（control node） | 你装了 Ansible、敲命令的那台机器。今天就是你的 Mac。 |
| 被管节点（managed node） | 被 Ansible 操作的机器。今天也是你的 Mac 自己（localhost）。 |
| inventory（清单） | 一个文本文件，写明「有哪些被管节点、它们怎么分组、怎么连接」。 |
| 模块（module） | Ansible 真正干活的小程序。`ping`、`copy`、`file`、`command` 都是模块。 |

工作流程（直白版）：

1. 你在控制节点敲 `ansible web -m ansible.builtin.copy -a "..."`。
2. Ansible 读 inventory，找出 `web` 组里有哪些机器。
3. 对每台机器：通过 **SSH**（今天用 `local` 本地连接代替）把 `copy` 模块的代码临时传过去。
4. 在被管节点上用 **Python** 运行这段模块代码，模块返回一段 JSON 结果（成功？有没有改动？）。
5. 删掉临时文件，把结果打印在你的终端上。

两个关键结论，面试必问：

- **agentless（无代理）**：被管节点不需要装任何 Ansible 软件，也没有常驻进程。只要有 SSH + Python 就能被管。（对比：Puppet、Chef 需要在每台机器装 agent。）
- **push 模式**：控制节点主动推过去执行。不是被管节点定时来拉。

### 2. 安装

```bash
brew install ansible
ansible --version
```

`ansible --version` 的输出里你要看懂三行：

```
ansible [core 2.xx.x]                         ← ansible-core 版本（引擎本体）
  config file = None                          ← 当前用的 ansible.cfg（今天没有，正常）
  python version = 3.xx.x (...)               ← Ansible 自己用的 Python（brew 自带的那个）
```

`brew install ansible` 装的是「ansible 社区包」= `ansible-core` 引擎 + 一大堆社区模块集合（collections）。今天只用 `ansible.builtin` 里的内置模块。

### 3. inventory：告诉 Ansible 管哪些机器

inventory 最常见的是 INI 格式。最小例子 `demo.ini`：

```ini
[db]
db1 ansible_host=10.0.0.21 ansible_user=ubuntu
db2 ansible_host=10.0.0.22 ansible_user=ubuntu
```

逐行解释：

- `[db]`：方括号里是**组名**。下面每一行是这个组里的一台主机。
- `db1`：主机的**名字（别名）**。Ansible 输出里显示的就是这个名字。
- `ansible_host=10.0.0.21`：真正去连的地址。如果不写，Ansible 就把 `db1` 当成主机名去解析 DNS。
- `ansible_user=ubuntu`：SSH 登录用哪个用户。
- 同一行后面的 `key=value` 叫**主机变量（host vars）**。以 `ansible_` 开头的是 Ansible 认识的「连接变量」。

还有两个**隐式组**，你不用写，它们永远存在：

- `all`：inventory 里的所有主机。
- `ungrouped`：没被放进任何组的主机。

#### 今天我们不连远程机器：本地连接

今天的被管节点就是你的 Mac 自己，不需要 SSH：

```ini
[local]
localhost ansible_connection=local ansible_python_interpreter="{{ ansible_playbook_python }}"
```

- `ansible_connection=local`：不走 SSH，直接在本机执行。（默认值是 `ssh`。）
- `ansible_python_interpreter="{{ ansible_playbook_python }}"`：被管节点上用哪个 Python 跑模块。`{{ ansible_playbook_python }}` 是 Ansible 内置变量，意思是「就用控制节点上 Ansible 自己正在用的那个 Python」。

**为什么 macOS 上一定要写这一行？** 不写的话，Ansible 会自动去找 Python（叫 interpreter discovery），在 Mac 上往往找到 `/usr/bin/python3`——那是苹果的占位程序，没装 Xcode 命令行工具时会弹窗让你装，或者跑起来缺模块、打一堆警告。官方文档对 localhost 推荐的就是这种写法。

#### 查看 inventory 的三个命令

```bash
ansible-inventory -i demo.ini --graph          # 画出组和主机的树状图
ansible-inventory -i demo.ini --host db1       # 看 db1 最终拿到的所有变量（JSON）
ansible db -i demo.ini --list-hosts            # 列出 db 组匹配到哪些主机（不真正连接）
```

`--graph` 的输出长这样：

```
@all:
  |--@ungrouped:
  |--@db:
  |  |--db1
  |  |--db2
```

> **坑预警**：inventory 写错了，Ansible 默认只给一个 WARNING 然后当作「没有主机」继续跑。今天的 `check.sh` 会设 `ANSIBLE_INVENTORY_UNPARSED_FAILED=True`，让写错直接报错——生产环境的 CI 里也应该这样设。

### 4. ad-hoc 命令：一条命令对一批机器干活

语法（背下来）：

```
ansible <主机模式> -i <inventory 文件> -m <模块> -a "<模块参数>"
```

| 部分 | 意思 |
|---|---|
| `<主机模式>` | 对谁执行：`all`、组名 `web`、主机名 `web1`、多个组 `web:db`、排除 `all:!db` |
| `-i` | 用哪个 inventory。**不写的话会去读 `/etc/ansible/hosts`**，通常不存在，于是报 `provided hosts list is empty` |
| `-m` | 用哪个模块。不写默认是 `command` |
| `-a` | 传给模块的参数，格式是 `key=value key=value`，整体用双引号包起来 |

#### 例 1：ping —— 检查能不能连上、能不能跑 Python

```bash
ansible all -i demo.ini -m ansible.builtin.ping
```

输出：

```
localhost | SUCCESS => {
    "changed": false,
    "ping": "pong"
}
```

- `localhost`：主机名。
- `SUCCESS`：执行成功，并且**没有改动**任何东西。
- `"ping": "pong"`：模块返回的数据。

**注意**：Ansible 的 `ping` 模块**不是**网络里的 ICMP ping。它是「连上去 → 跑一段 Python → 回 pong」，所以它同时验证了：连接通、认证通、Python 能用。

#### 例 2：command —— 在被管节点上执行一条命令

```bash
ansible local -i demo.ini -m ansible.builtin.command -a "uname -s"
```

输出：

```
localhost | CHANGED | rc=0 >>
Darwin
```

- `CHANGED`：`command` 模块不知道你的命令改没改东西，所以**永远报 CHANGED**。
- `rc=0`：命令的退出码（return code），0 表示成功。
- `>>` 下面是命令的标准输出。

`command` 不经过 shell，所以**不支持** `|`、`>`、`&&`、`$HOME` 这类 shell 语法。需要这些时才用 `ansible.builtin.shell` 模块——但它同样永远 CHANGED，而且有注入风险，能不用就不用。

#### 例 3：file —— 管理目录/文件的「状态」

```bash
ansible local -i demo.ini -m ansible.builtin.file -a "path='/Users/you/demo/data' state=directory mode=0755"
```

- `path=`：要管的路径。路径用单引号包住，防止路径里有空格时被拆开。
- `state=directory`：我要的**最终状态**是「这里有个目录」。不存在就建（连父目录一起，相当于 `mkdir -p`），已存在就什么都不做。
- `mode=0755`：权限。前面的 `0` 别省，表示八进制。

第一次跑：`localhost | CHANGED`（目录被创建了）。
第二次跑：`localhost | SUCCESS`（目录已经是你要的样子，什么都没改）。

这就是**幂等（idempotent）**：同一个操作跑 1 次和跑 100 次，结果一样，而且第 2 次起报告「没改动」。第 4 课会专门讲，今天先有个印象——**`state=` 描述的是「结果」，不是「动作」**。

`state` 常用值：`directory`（目录）、`touch`（空文件/更新时间）、`absent`（删除，不存在也不报错）。

#### 例 4：copy —— 把内容写进文件

```bash
ansible local -i demo.ini -m ansible.builtin.copy -a "dest='/Users/you/demo/data/a.txt' content='hello' mode=0644"
```

- `dest=`：目标文件路径。
- `content=`：直接把这段文字写进文件（另一种用法是 `src=` 从控制节点拷文件）。
- 文件内容和权限都已经对了，再跑就是 `SUCCESS`；你手动改了文件内容，再跑就会被改回来，报 `CHANGED`。

#### 输出里的四种状态

| 状态 | 含义 | 你该怎么想 |
|---|---|---|
| `SUCCESS` | 成功，没改动 | 最理想的「第二次运行」 |
| `CHANGED` | 成功，有改动 | 第一次运行正常；第二次还出现就说明不幂等 |
| `FAILED` | 模块执行失败 | 看 `msg` 字段 |
| `UNREACHABLE` | 连不上 | 网络/SSH/认证问题，模块根本没跑 |

只要有任何一台 FAILED 或 UNREACHABLE，`ansible` 命令的退出码就不是 0——所以在 `set -euo pipefail` 的脚本里，失败会让脚本立刻停下。

#### 常用开关

```bash
ansible all -i demo.ini -m ansible.builtin.ping -o     # -o：每台主机输出压成一行，适合 grep
ansible all -i demo.ini -m ansible.builtin.ping -v     # -v / -vvv：越多越详细，排障用
ansible all -i demo.ini -m ansible.builtin.ping --limit web1   # 在模式里再缩小范围
```

（`--become` / `-b` 是「提权成 root 执行」，Linux 服务器上改系统文件要用。今天在 Mac 上不用，别乱加。）

### 5. 为什么写 `ansible.builtin.ping` 而不是 `ping`

`ansible.builtin.ping` 叫 **FQCN（完全限定集合名）**：`命名空间.集合名.模块名`。
写短名 `ping` 现在也能跑，但当你装了别的 collection、里面恰好也有叫 `copy` 的模块时，短名可能解析到你没想到的那个。ansible-lint（第 13 课）会对短名报警。**从第一天起就写 FQCN**，今天的检查脚本会强制。

### 6. 查文档：ansible-doc

不会写参数时别去搜索引擎乱抄，先问本地文档：

```bash
ansible-doc ansible.builtin.copy        # 完整文档，最下面有 EXAMPLES
ansible-doc -s ansible.builtin.file     # 只看参数速查
ansible-doc -l | grep builtin           # 列出所有内置模块
```

### 7. ad-hoc 和 playbook 的分工

- **ad-hoc**：一次性、临时的操作。查一下所有机器的磁盘、紧急重启一个服务、确认一批机器都连得上。
- **playbook**（第 3 课）：要重复执行、要进 git、要 code review 的操作。

真实工作里：**排障和巡检用 ad-hoc，变更用 playbook**。今天的练习把 ad-hoc 包进 bash 脚本，是为了让你练熟语法，不代表生产里应该用脚本堆 ad-hoc 来做变更。

---

## 三、练习

| 文件 | 难度 | 内容 |
|---|---|---|
| `ex1_inventory.ini` | 基础 | 写出第一个 inventory：两个组、本地连接、别名 + `ansible_host` |
| `ex2_adhoc.sh` | 基础 | 补全 4 条 ad-hoc 命令：ping / command / file / copy，并且要幂等 |
| `ex3_maintenance.sh` | 小实战 | 写一个「维护页开关」脚本：`on` 上线维护页、`off` 下线，只作用于 `web` 组，可重复执行 |

做法（和 rustlings 一样）：

1. 打开文件，读注释里的要求，把 `TODO` 的地方写完。
2. 运行 `./check.sh` 看结果。只想检查某一题：`./check.sh 2`。
3. 全部 ✓ 之前不要打开 `SOLUTION_做完再看.md`。

练习 2、3 都依赖练习 1 的 inventory，所以 **ex1 不过，后面两题会直接跳过**。

运行产生的文件都在 `out/` 目录，已经写进 `.gitignore`，不会被提交。

---

## 四、常见坑

1. **忘了 `-i`**：Ansible 去读 `/etc/ansible/hosts`，报 `provided hosts list is empty, only localhost is available`，然后对你的组名报 `Could not match supplied host pattern`。看到这两句，第一反应就是检查 `-i`。
2. **以为 `ping` 模块是 ICMP ping**：它要 SSH 能登录 + 目标机有 Python 才会 pong。机器 ICMP 能 ping 通、Ansible ping 失败是很常见的事，原因多半是 SSH 用户/密钥或 Python。
3. **`-a` 里的引号**：外层用双引号（这样 `$OUT_DIR` 这类 bash 变量能展开），里面的值用单引号（`path='...'`），路径有空格也不会被拆开。反过来外层用单引号，`$OUT_DIR` 就不会展开，原样传给 Ansible。
4. **什么都用 `command`/`shell`**：`-m ansible.builtin.shell -a "mkdir -p x && echo hi > x/a.txt"` 能跑，但永远 CHANGED、不管权限、没法判断到底改没改——这就失去了用 Ansible 的意义。有专用模块（file/copy/…）就用专用模块。
5. **macOS 上不写 `ansible_python_interpreter`**：轻则每次一堆 interpreter discovery 警告，重则弹窗让你装 Xcode 命令行工具或者模块直接报错。

---

做完后：

```bash
git add day05-ansible-adhoc
git commit -m "day05 ansible-adhoc"
git push
```
