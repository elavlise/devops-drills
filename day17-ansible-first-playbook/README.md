# Day 17/90 · Ansible 第 3/15 课 · 第一个 playbook（package / copy / file 模块）

预计用时：30–45 分钟（check.sh 每跑一次约 1–2 分钟，因为要从干净容器装软件）

---

## 一、为什么要学

前两课你用 ad-hoc 命令（`ansible web -m ping`）一次只做一件事，做完就没了，没有留下记录。工作里真正的需求是：「给这 40 台新机器装 nginx、建好目录、放好配置文件，下个月再来 10 台照做一遍」。这件事要写成**文件**：能进 git、能走 merge request 审批、能被任何同事重复执行，结果每次都一样。这个文件就是 **playbook**。

你在 HPB 那边用 Terraform 管 Azure 资源，是「把**基础设施**写成代码」；Ansible playbook 管的是「机器**里面**的配置」：装什么包、放什么文件、文件什么权限。面试问到 Ansible，第一句一定是「你写过 playbook 吗」。今天就写。

---

## 二、知识点详解

### 0. 今天的实验环境（先看懂再动手）

本课的「服务器」是本机 Docker 里一个 ubuntu:24.04 容器，名字叫 `day17-web`。相关文件都已写好，**照抄即可**：

| 文件 | 作用 |
|---|---|
| `lab.sh` | `./lab.sh up` 起一个干净容器并装好 python3；`./lab.sh down` 删掉它 |
| `inventory.ini` | 主机清单：`web` 组里有一台 `day17-web`，连接方式是 `docker exec`，不走 SSH |
| `ansible.cfg` | 让你在本目录运行 `ansible-playbook` 时自动用上面的 inventory，不用每次写 `-i` |

为什么目标机要装 python3？Ansible 的模块大多是 Python 程序：控制端（你的 Mac）把模块代码传到目标机，在目标机上用 Python 执行，执行完把结果（JSON）传回来。所以**目标机必须有 Python**，控制端不需要在目标机上装任何 agent。这就是常说的「Ansible 是 agentless（无代理）的」。

`inventory.ini` 里的 `[web:vars]` 是你第 2 课学过的「组变量」，只是这次写在 INI 里：

```ini
[web]
day17-web

[web:vars]
ansible_connection=community.docker.docker
ansible_python_interpreter=/usr/bin/python3
```

- `ansible_connection=community.docker.docker`：不用 SSH，改用 `docker exec` 进容器。真实工作中默认是 SSH，第 14 课会做。
- `ansible_python_interpreter`：直接告诉 Ansible Python 在哪，省得它每次去探测并打印警告。

先确认环境能通（应看到 `"ping": "pong"`）：

```bash
cd day17-ansible-first-playbook
./lab.sh up
ansible web -m ansible.builtin.ping
```

> 运行 `lab.sh up` 时出现 `debconf: delaying package configuration...` 是 apt 的正常提示，不是错误。

---

### 1. playbook 的结构：play → task → module

先看一个最小、能跑的 playbook（下面称「示例 A」）：

```yaml
---
- name: Demo play
  hosts: web

  tasks:
    - name: Install curl
      ansible.builtin.package:
        name: curl
        state: present

    - name: Create /opt/demo
      ansible.builtin.file:
        path: /opt/demo
        state: directory
        mode: "0755"
```

逐行解释：

| 行 | 含义 |
|---|---|
| `---` | YAML 文档开头的标记。写上是规范（ansible-lint 会要求），不写也能跑 |
| `- name: Demo play` | 开始一个 **play**。最外层是一个**列表**（`-` 开头），列表里每一项是一个 play。`name` 是给人看的名字，会显示在输出里 |
| `hosts: web` | 这个 play 对 inventory 里哪些主机生效。写组名 `web`，也可以写 `all` |
| `tasks:` | 这个 play 要执行的**任务列表** |
| `- name: Install curl` | 一个 **task**。每个 task 都要写 `name`，描述「要达到什么状态」 |
| `ansible.builtin.package:` | 这个 task 调用的 **module（模块）**，也就是真正干活的程序 |
| `name: curl` / `state: present` | 传给模块的**参数**，比模块名多缩进 2 格 |

三层关系一句话：**一个 playbook 有一个或多个 play；一个 play 指定「对哪些主机」做「哪些 task」；一个 task 调用一个 module 并给它参数。**

运行方式：

```bash
ansible-playbook --syntax-check demo.yml   # 只检查语法，不连主机（先跑这个，便宜）
ansible-playbook demo.yml                  # 真正执行
ansible-playbook demo.yml -v               # 多打印一些细节，排错时用
```

执行顺序：Ansible 是**一个 task 在所有主机上跑完，再进入下一个 task**，从上到下。某台主机上某个 task 失败了，这台主机后面的 task 就不再执行。

---

### 2. YAML 只需要掌握三件事

YAML 是 playbook 的语法，错误 80% 出在这里。

**① 缩进只用空格，不用 Tab；同一层级必须对齐。** 本课统一每层 2 个空格。

**② `key: value` 是映射（字典），冒号后面必须有一个空格。**

```yaml
name: curl        # 正确
name:curl         # 错误：冒号后没有空格，YAML 会把整行当成一个字符串
```

**③ `- ` 开头是列表的一项。** `tasks:` 下面每个 `- name:` 就是列表里的一个 task。

**缩进决定「谁属于谁」。** 看这两段的区别：

```yaml
# 正确：dest 比 copy 多缩进 2 格，是 copy 模块的参数
    - name: Copy file
      ansible.builtin.copy:
        src: files/a.conf
        dest: /etc/a.conf

# 错误：dest 和 copy 对齐了，变成了 task 自己的关键字
    - name: Copy file
      ansible.builtin.copy:
        src: files/a.conf
      dest: /etc/a.conf
```

第二种 Ansible 会报 `conflicting action statements: ansible.builtin.copy, dest`。意思是：它以为这个 task 同时调用了两个模块 `copy` 和 `dest`。**看到这个报错，第一反应就是查缩进。**

---

### 3. 模块名写完整名（FQCN）

FQCN（Fully Qualified Collection Name）就是「集合名.模块名」的完整写法：

```yaml
ansible.builtin.copy:   # 推荐：完整名，一眼看出来自 ansible.builtin 集合
copy:                   # 能跑，但不规范
```

为什么必须写完整名：不同集合里可能有同名模块（比如两个集合都有 `copy`），短名会让 Ansible 去猜用哪个。ansible-lint 的 `fqcn` 规则会报短名，**本课 check.sh 也会判短名失败**。

模块名拼错（比如 `ansible.builtin.packages`）会报：
`couldn't resolve module/action 'ansible.builtin.packages'`。看到这个就去核对拼写。

---

### 4. `ansible.builtin.package`：装软件包

```yaml
- name: Install tree
  ansible.builtin.package:
    name: tree
    state: present
```

| 参数 | 含义 |
|---|---|
| `name` | 包名。装多个可以写成列表：`name: [tree, jq]` |
| `state` | `present`：要装上（已经装了就什么都不做）；`absent`：要卸掉；`latest`：要最新版（**慎用**，见下） |

- `package` 是一个**通用**模块：它会查看目标机用什么包管理器（Ubuntu 是 apt，RHEL 是 dnf），然后替你调用。好处是 playbook 换发行版也能用；代价是只能用各包管理器共有的参数。
- 需要 apt 特有功能（比如先 `apt update`）时，改用 `ansible.builtin.apt`，它有 `update_cache: true` 参数。本课的 `lab.sh up` 已经提前 `apt-get update` 过，所以 `package` 够用。
- 为什么不用 `latest`：每次跑 playbook 都可能把生产机器上的软件**悄悄升级**，出问题都不知道是哪次升级引起的。生产环境用 `present`，升级要单独做、单独审批。

---

### 5. `ansible.builtin.file`：管目录、权限、软链接、删除

`file` 模块**不写文件内容**，它只管「路径上应该是什么东西、什么权限」。核心参数是 `path` 和 `state`：

| `state` 取值 | 含义 |
|---|---|
| `directory` | 确保 path 是一个目录（不存在就建，父目录也会一起建） |
| `file` | 确保 path 是已存在的文件（默认值，**不会**创建文件，文件不存在会报错，只用来改权限） |
| `link` | 确保 path 是一个**软链接**，指向 `src` |
| `absent` | 确保 path **不存在**（是文件就删文件，是目录就整个删掉） |
| `touch` | 不存在就建一个空文件（少用，因为它每次都会更新时间戳） |

**合法取值只有这几个**，写 `dir`、`folder`、`delete` 都会报错：
`value of state must be one of: absent, directory, file, hard, link, touch, got: dir`。

建目录：

```yaml
- name: Create /opt/demo
  ansible.builtin.file:
    path: /opt/demo
    state: directory
    mode: "0755"
```

建软链接（重点：**`path` 是链接本身，`src` 是它指向的目标**）：

```yaml
# 效果等同于：ln -s /opt/app/v2 /opt/app/current
- name: Point current to v2
  ansible.builtin.file:
    path: /opt/app/current   # 链接本身（要新建的那个）
    src: /opt/app/v2         # 它指向谁（已经存在的那个）
    state: link
```

记忆法：`path` 是 file 模块**永远**在操作的那个对象，不管 state 是什么。建链接时，被创建的是链接，所以链接是 `path`。

删除：

```yaml
- name: Remove old config
  ansible.builtin.file:
    path: /etc/demo/old.conf
    state: absent
```

文件本来就不存在，这个 task 显示 `ok`，不会报错。这正是「声明期望状态」的意思。

---

### 6. `ansible.builtin.copy`：把文件放到目标机上

两种用法，二选一：

**用法 ①：`src`，把控制端（你的 Mac）上的文件拷过去**

```yaml
- name: Copy app config
  ansible.builtin.copy:
    src: files/app.conf          # 控制端路径；相对路径会在 playbook 旁边的 files/ 目录里找
    dest: /etc/demo/app.conf     # 目标机上的路径（写完整文件名）
    mode: "0644"
```

**用法 ②：`content`，内容直接写在 playbook 里（适合一两行的小文件）**

```yaml
- name: Write a one-line file
  ansible.builtin.copy:
    dest: /etc/demo/version
    content: "v1.2.3\n"
    mode: "0644"
```

- `content` 用**双引号**包起来时，`\n` 才会被 YAML 解释成换行符；单引号里的 `\n` 就是字面上的反斜杠加 n。
- 为什么末尾要 `\n`：Linux 约定文本文件每一行都以换行结尾。没有换行的文件，`cat` 后提示符会粘在内容后面，`wc -l` 也会少算一行，很多工具会出怪问题。
- `src` 和 `content` 只能用一个。
- copy 的幂等原理：它先比较目标机上已有文件的校验和（checksum），内容和权限都一样就什么都不做（`ok`）；不一样才覆盖（`changed`）。

---

### 7. mode 的坑：一律写成带引号的 4 位字符串

```yaml
mode: "0644"   # ✓ 正确：字符串，Ansible 按八进制理解，就是 rw-r--r--
mode: 0644     # 能跑，但不规范：靠 YAML 把 0 开头的数当八进制，ansible-lint 会报
mode: 644      # ✗ 错误：YAML 把它当成十进制 644，换算成八进制是 1204，权限全乱了
```

第三种不会报错，**静默**给你一个错误的权限，这是最危险的。`mode: 700` 实际变成八进制 `1274`（带上了 sticky 位，权限也全不对）。

规则很简单：**mode 一律写成带引号的 4 位字符串**，`"0644"`、`"0755"`、`"0700"`。本课 check.sh 会把没加引号的 mode 判失败。

另外，凡是 `copy` 和 `file`（建目录、建文件）都**显式写 mode**。不写的话，权限由目标机的 umask 决定，不同机器结果可能不一样，这对安全审计不利（你做合规的应该懂）。

> 本课容器里 Ansible 以 root 身份执行，所以文件 owner 都是 root。真实服务器上你通常用普通用户 SSH 登录，需要在 play 里加 `become: true` 来提权（相当于 sudo），这个以后会用到。

---

### 8. 看懂输出：ok / changed / failed，以及「跑两次」

运行示例 A，第一次输出大致如下：

```
TASK [Install curl] ***********************************
changed: [day17-web]

TASK [Create /opt/demo] *******************************
changed: [day17-web]

PLAY RECAP ********************************************
day17-web  : ok=3  changed=2  unreachable=0  failed=0 ...
```

（`ok=3` 里多出来的 1 是 Ansible 自动执行的 `Gathering Facts`，第 5 课讲。）

**再跑一次**，两个 task 都会显示 `ok`，RECAP 是 `changed=0`：因为包已经装了、目录已经在了、权限也对，模块检查后发现「现状 = 期望状态」，什么都不做。

| 状态 | 含义 |
|---|---|
| `ok` | 检查过了，已经是期望状态，**没动**它 |
| `changed` | 不是期望状态，**改了** |
| `failed` | 出错了，这台主机停止执行后面的 task |

这个性质叫**幂等（idempotent）**：同一个 playbook 跑 1 次和跑 100 次，结果一样，而且第二次开始不再改动任何东西。`package`、`copy`、`file` 天生幂等，因为它们都是「声明期望状态」，而不是「执行一条命令」。第 4 课会专门讲怎么保持幂等。今天你只需要记住一个检验方法：**跑两次，第二次必须 changed=0**。check.sh 就是这么检查的。

---

## 三、练习（3 道）

做题顺序：先 `./lab.sh up` 起容器，然后每改一点就跑一次：

```bash
ansible-playbook --syntax-check ex1_fill.yml   # 先查语法
ansible-playbook ex1_fill.yml                  # 再执行
ansible-playbook ex1_fill.yml                  # 再跑一次，看 changed 是不是 0
docker exec day17-web cat /etc/motd            # 进容器看结果
docker exec day17-web stat -c '%a %n' /opt/drills
```

| 文件 | 类型 | 内容 |
|---|---|---|
| `ex1_fill.yml` | 填空，5 个 TODO | 装 tree、建 /opt/drills 目录、用 content 写 /etc/motd |
| `ex2_fix.yml` | 改错，4 处已标出位置和类型 | 模块名、state 取值、缩进、mode 写法 |
| `ex3_site.yml` | 骨架，手写约 15 行 | 用 package/copy/file 部署一个 nginx 静态站点，包括建软链接、删默认站点 |

题目要求都写在各文件开头的注释里。

全部做完后运行：

```bash
./check.sh
```

它会**删掉并重建** `day17-web` 容器，从干净环境把三道题各跑两遍并逐项检查（约 1–2 分钟），然后打印每题的 ✓/✗ 和具体失败原因。检查完容器会留着，方便你进去查看；不用了就 `./lab.sh down`。

---

## 四、常见坑

1. **缩进错一格，报一个看不懂的错。** `conflicting action statements` 基本就是模块参数缩进和模块名对齐了；`YAML parsing failed: Mapping values are not allowed in this context` 多半是冒号后面少了空格或缩进乱了。先跑 `--syntax-check`，报错里的 `Origin: 文件名:行:列` 就是出错位置。注意：`--syntax-check` 只查结构，**参数取值错**（比如 `state: dir`）要真正运行才会报出来。
2. **`mode: 644` 不加引号也不加 0。** 不会报错，但会静默给你一个乱掉的权限。一律写 `"0644"`。
3. **软链接的 `path` 和 `src` 写反。** 报错 `src file does not exist, use 'force=yes' if you really want to create the link`，意思是它在找一个不存在的目标。**不要**照提示加 `force: true`，那会创建一个指向不存在路径的坏链接。正确做法是把 path 和 src 对调。
4. **在 playbook 目录之外运行。** 必须先 `cd day17-ansible-first-playbook` 再运行 `ansible-playbook`，否则读不到本目录的 `ansible.cfg` 和 inventory，输出 `skipping: no hosts matched`，**什么都没做却也不报错**（退出码是 0）。看到 `no hosts matched` 就检查当前目录和 inventory。
5. **想偷懒用 `ansible.builtin.shell: apt-get install -y nginx`。** 能跑，但每次都显示 changed，失去了幂等，也看不出机器到底有没有变化。本课 check.sh 会直接判失败。

---

做完提交：

```bash
git add day17-ansible-first-playbook
git commit -m "day17 ansible first playbook"
git push
```
