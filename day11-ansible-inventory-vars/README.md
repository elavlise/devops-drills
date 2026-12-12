# Day 11/90 · Ansible 第 2/15 课 · inventory 分组与 group_vars / host_vars

预计用时：30–45 分钟

---

## 为什么要学

你接手一个项目：50 台机器，分 prod 和 staging 两套环境，每套里有 web 和 db。领导说「把 prod 的 web 日志级别调成 warn，staging 保持 info，web2 正在排障先开 debug」。

如果变量全写死在 playbook 里，你得复制三份 playbook。正确做法是：**playbook 只写「做什么」，inventory 负责「对谁做」，group_vars/host_vars 负责「每台机器的参数不一样在哪」**。同一份 playbook，换个 inventory 就能跑 prod 或 staging。

面试官问「你们怎么用 Ansible 管理多环境？」，标准答案的骨架就是今天这课。

---

## 知识点详解

### 0. 本课要用到的 4 条命令（都只读，不改任何机器）

```bash
ansible-inventory -i <inventory文件> --graph              # 画出分组树
ansible-inventory -i <inventory文件> --host <主机> --yaml # 这台机器最终拿到哪些变量
ansible -i <inventory文件> '<主机模式>' --list-hosts      # 这个模式会选中哪些机器
ansible -i <inventory文件> <主机> -m debug -a var=<变量名> # 打印某台机器的某个变量
```

- `ansible-inventory` 专门用来「看 inventory」，不连接任何机器，最适合排查分组和变量。
- `--list-hosts` 只列出会被选中的机器，不执行任何东西。**跑任何危险命令之前，先用它确认目标**——这是好习惯。
- `-m debug -a var=xxx`：`debug` 模块只是把变量打印出来，用来确认变量到底是多少。

---

### 1. INI 格式：组 = 方括号

```ini
[web]
web1
web2

[db]
db1
```

逐行解释：
- `[web]`：开始一个叫 `web` 的组，下面每一行是一台主机，直到下一个 `[...]`。
- `web1`：主机名。可以是 IP、域名，也可以是一个「别名」（真实地址用 `ansible_host` 另外指定，见第 3 节）。
- 同一台主机可以出现在多个组里（例如 web1 既在 `web` 组也在 `prod` 组），这很常见。

Ansible 还有两个**自动存在**的组，你不用写：
- `all`：所有主机。
- `ungrouped`：不属于任何组（除 all 外）的主机。

组名规则：用字母、数字、下划线。**不要用横线 `-`**（`prod-web` 这种组名会报警告），主机名用横线没问题。

---

### 2. 父子组：`[父组:children]`

```ini
[prod_web]
web1
web2

[prod_db]
db1

[prod:children]
prod_web
prod_db
```

- `[prod:children]` 的意思是：`prod` 这个组**没有直接的主机**，它的成员是下面列出的**组**。
- 结果：`prod` = `prod_web` + `prod_db` = web1、web2、db1。
- ⚠️ `:children` 下面**只能写组名**。写了一个不存在的组名（比如把主机名 `db1` 写进去），新版 Ansible 直接报错：
  `Section [prod:children] includes undefined group 'db1'`

验证：

```bash
ansible-inventory -i inventory.ini --graph
```

输出（`@` 开头的是组，缩进表示父子关系）：

```
@all:
  |--@ungrouped:
  |--@prod:
  |  |--@prod_web:
  |  |  |--web1
  |  |  |--web2
  |  |--@prod_db:
  |  |  |--db1
```

---

### 3. 行内变量：能用，但只用于「连接信息」

```ini
[web]
web1 ansible_host=10.0.1.11
web2 ansible_host=10.0.1.12
```

- 格式是 `主机名 key=value key=value`，**等号两边不能有空格**。写成 `ansible_host = 10.0.1.11` 会报错 `Expected key=value host variable assignment`。
- `ansible_host`：这台机器真实的连接地址。主机名 `web1` 是给人看的名字，`ansible_host` 是机器真正的 IP。

还有一种 `[组名:vars]` 写法：

```ini
[web:vars]
http_port=8080
```

**工作中的规矩：inventory 只放「有哪些机器、怎么分组、怎么连」，业务变量全部放 group_vars / host_vars 目录。** 原因：
1. INI 里只能写简单的值，写不了列表和字典；
2. 变量多了 inventory 会乱成一团，git diff 看不清改了什么；
3. 后面学 ansible-vault 加密密码时，要加密的是 group_vars 里的单个文件，变量写在 inventory 里就没法单独加密。

---

### 4. group_vars/ 和 host_vars/：按「文件名」自动匹配

目录结构：

```
ex1/
├── inventory.ini
├── group_vars/
│   ├── all.yml      ← 对所有主机生效
│   └── prod.yml     ← 对 prod 组（含子组里的主机）生效
└── host_vars/
    └── db1.yml      ← 只对 db1 这一台生效
```

规则只有三条：
1. `group_vars/` 和 `host_vars/` 要放在 **inventory 文件的同一个目录**（或 playbook 同目录，第 3 课再讲）。
2. **文件名 = 组名或主机名** + `.yml`。`host_vars/web-1.yml` 不会给 `web1` 用——而且 **Ansible 不报错**，变量就是悄悄不生效。这是最难查的一类 bug。
3. 文件内容是 YAML：`key: value`（冒号后面**必须有一个空格**）。

`group_vars/prod.yml` 的例子：

```yaml
---
app_env: prod
http_port: 8080
```

- `---`：YAML 文件的开头标记，可写可不写，写上是好习惯。
- `app_env: prod`：变量 app_env 的值是字符串 prod。
- `http_port: 8080`：没有引号 → 整数 8080。写成 `"8080"` 就变成字符串了。端口、数量这类数字**不要加引号**。

⚠️ 常见写错：在 YAML 里写成 INI 的 `http_port=8080`。YAML 会把整行当成一个字符串，Ansible 报：
`failed to combine variables, expected dicts but got a 'dict' and a '...Str'`
看到「expected dicts」就去找那个 vars 文件里是不是有一行没有冒号。

验证某台机器最终拿到的变量：

```bash
ansible-inventory -i inventory.ini --host db1 --yaml
```

```yaml
ansible_connection: local
ansible_python_interpreter: '{{ ansible_playbook_python }}'
app_env: prod
db_role: primary
```

这就是 db1 「合并后」的全部变量：all.yml + prod.yml + host_vars/db1.yml。

> 关于 `group_vars/all.yml` 里已经写好的两行：我们的主机名是假的（web1、db1……），用 `ansible_connection: local` 让它们全部连本机；`ansible_python_interpreter: "{{ ansible_playbook_python }}"` 让 Ansible 直接用它自己所在的 Python，避免 macOS 上的解释器探测警告。所以你可以真的跑 `ansible -i ex1/inventory.ini all -m ping`，4 台「机器」都会回 pong。

---

### 5. 同一个变量在多处定义，谁赢？（今天记 4 层就够）

从**弱到强**：

```
group_vars/all.yml   <   父组的 group_vars   <   子组的 group_vars   <   host_vars/<主机>.yml
```

一句话记忆：**越具体越优先**。全体默认 < 组 < 更小的组 < 单台机器。

例子：`all.yml` 写 `log_level: info`，`prod.yml` 写 `log_level: warn`，`host_vars/web2.yml` 写 `log_level: debug`：
- staging 的机器 → info（只有 all 定义了）
- prod 的 web1 → warn（prod 比 all 具体）
- prod 的 web2 → debug（host_vars 最具体）

**放变量的原则**：大多数机器一样的 → all.yml 当默认值；一组共同的 → 该组文件；只有一台特殊 → host_vars。**不要**为了省事给每台机器都建 host_vars——50 台机器就是 50 个文件，改一个值要改 50 处。

两个「平级」的组（比如 web 和 prod，谁也不是谁的子组）定义了同一个变量，按组名字母顺序后面的赢。别依赖这个规则——**设计上就不要让平级组定义同一个变量**。完整的 22 层优先级在第 10 课讲。

---

### 6. YAML 格式的 inventory

和 INI 是同一个东西，换一种写法。云上项目、大公司里 YAML 版更常见，因为它和 group_vars 风格统一。

```yaml
---
all:
  children:
    web:
      hosts:
        web1:
        web2:
    db:
      hosts:
        db1:
```

逐行解释：
- `all:` → 顶层永远是 all。
- `children:` → all 下面的子组。
- `web:` → 一个组。
- `hosts:` → 这个组直接包含的主机。
- `web1:` → 一台主机。**后面的冒号不能省**：在 YAML 里它是一个「key」，值为空。
- 缩进固定用 **2 个空格**，**不能用 Tab**。缩进错一格，结构就变了。

一台主机放进多个组，就在每个组的 `hosts:` 下面各写一次：

```yaml
    prod:
      hosts:
        web1:
        db1:
```

在 YAML inventory 里写父子组，就是在组下面再写 `children:`（今天的练习用不到，知道有就行）。

---

### 7. 主机模式（host pattern）：选中一批机器

命令行上 `ansible <模式> ...`、以后 playbook 里的 `hosts: <模式>`，用的都是同一套语法：

| 写法 | 含义 | 例子 |
|---|---|---|
| `web` | 一个组 | web 组的所有机器 |
| `web:db` | 并集（或） | web 或 db 里的机器 |
| `prod:&web` | 交集（且） | 既在 prod 又在 web |
| `web:!prod` | 排除（非） | 在 web 但不在 prod |
| `all` | 全部 | |

```bash
ansible -i ex1/inventory.ini 'prod:&web' --list-hosts
```

```
  hosts (2):
    web1
    web2
```

⚠️ **在 zsh 里模式一定要用单引号包住**：`&` 会让命令跑到后台，`!` 会触发历史展开。不加引号会出现莫名其妙的报错。

工作中最常用的是 `--limit`：playbook 写 `hosts: web`，执行时临时只打其中一部分：

```bash
ansible-playbook -i inventory.ini site.yml --limit 'web:!prod'   # 先只在 staging 的 web 上跑
```

（playbook 第 3 课才写，这里先认识。）

---

### 8. 一个大坑：inventory 写错了，ansible 退出码还是 0

```bash
ansible -i 写错了的inventory.ini all -m ping
echo $?    # 输出 0 ！
```

inventory 解析失败时，`ansible` 只打一条 WARNING：`Unable to parse ... as an inventory source`，然后「没有机器可跑」，**照样返回成功**。放在 CI 里，流水线会显示绿色，实际上什么都没做。

防法：设置环境变量（或写进 ansible.cfg 的 `[inventory]` 段 `unparsed_is_failed = True`）：

```bash
export ANSIBLE_INVENTORY_UNPARSED_FAILED=True
```

本课的 check.sh 已经这样设置了。

---

## 练习（3 道）

| 题 | 文件 | 类型 | 内容 |
|---|---|---|---|
| 练习 1 | `ex1/` 下 4 个文件 | 填空，6 个 TODO | INI 分组、父子组、group_vars、host_vars、交集/排除模式 |
| 练习 2 | `ex2/` 下 3 个文件 | 改错，4 个 BUG（位置和类型都标了） | 行内变量空格、children 写了主机名、host_vars 文件名、YAML 写成 INI |
| 练习 3 | `ex3/` 下 6 个文件 | 骨架，9 个 TODO，手写约 15 行 | 用 YAML 写 inventory，按优先级把变量放到正确的层 |

每个文件开头的注释就是题目要求，先读完注释再动手。

自查思路：每改完一个 TODO，就用第 0 节的命令看一眼结果，不要全写完才跑 check.sh。

运行检查：

```bash
bash day11-ansible-inventory-vars/check.sh
```

需要 `ansible`（`brew install ansible`，第 1 课应该已经装过）。

---

## 常见坑

1. **host_vars / group_vars 文件名和主机名、组名差一个字**：变量悄悄不生效，不报错。排查方法永远是 `ansible-inventory --host <主机> --yaml` 看最终结果。
2. **YAML 冒号后面没空格**（`app_env:prod`）或写成 INI 的 `app_env=prod`：两种写法 YAML 都会把整行当成一个字符串，Ansible 报 `expected dicts`。
3. **`:children` 下面写了主机名**：children 只能写组名。
4. **INI 行内变量等号两边加空格**：`ansible_host = 1.2.3.4` 直接解析失败。
5. **zsh 里主机模式不加单引号**：`prod:&web` 里的 `&` 会把命令丢到后台，结果看起来像「什么都没发生」。

---

做完后：

```bash
git add day11-ansible-inventory-vars
git commit -m "day11 ansible inventory groups and vars"
git push
```
