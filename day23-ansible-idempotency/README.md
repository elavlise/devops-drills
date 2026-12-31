# Day 23/90 · Ansible 第 4/15 课 · 幂等性（为什么少用 shell/command，changed vs ok）

预计用时：30–45 分钟

---

## 1. 为什么要学

凌晨 3 点，生产上 20 台机器有 3 台配置不对，值班的人要做的就是「把 playbook 再跑一遍」。
这时候只有一个问题：**再跑一遍安全吗？** 如果你的 playbook 里写着 `echo "xxx" >> 配置文件`，那 17 台好机器的配置文件会各多出一行，好机器也被你搞坏了。

**幂等性（idempotency）就是「跑一次和跑一百次，结果一样」。** 它是 Ansible、Terraform、Kubernetes 这一类工具的地基，也是 DevOps 面试里出现频率最高的概念之一。今天学完，你要能做到：自己写的 playbook 连跑两次，第二次 `changed=0`。

---

## 2. 本课文件

```
day23-ansible-idempotency/
├── README.md               ← 本文件
├── inventory.ini           ← 只有 localhost 一台主机
├── .gitignore              ← 忽略 sandbox/（隐藏文件，ls -a 才看得见）
├── files/index.html        ← 练习 3 要复制的网页
├── ex1_fill.yml            ← 练习 1：填空
├── ex2_fix.yml             ← 练习 2：改错
├── ex3_site.yml            ← 练习 3：小实战
├── check.sh                ← 自动检查
└── SOLUTION_做完再看.md     ← 参考答案 + 面试题
```

所有练习只会在本课文件夹下的 `sandbox/` 里建文件，不会动你 Mac 上的任何系统配置，也不需要 sudo。`sandbox/` 已经被 `.gitignore` 忽略，不会被 commit。

---

## 3. 知识点详解

### 3.1 幂等性 & PLAY RECAP 里的 ok / changed / failed

Ansible 的每个 task 跑完都会报一个状态：

| 状态 | 意思 |
|---|---|
| `ok` | 检查过了，**本来就是目标状态**，什么都没改 |
| `changed` | 本来不是目标状态，**我动手改了** |
| `failed` | 出错了 |

最后的 PLAY RECAP 是汇总。比如：

```
PLAY RECAP *********************************************************
localhost   : ok=3    changed=3    unreachable=0    failed=0    skipped=0 ...
```

注意：**`ok=3` 是「成功的 task 总数」，包含了 changed 的那 3 个**。所以上面这行的意思是：3 个 task 全成功，其中 3 个改了东西。

**判断一份 playbook 是否幂等的标准做法：连跑两次。**

- 第一次：`changed` 大于 0 很正常（东西还没建）。
- 第二次：**必须 `changed=0`**。不是 0，就说明有 task 在「明明已经是对的，还去改」或者「谎报自己改了」。

这就是检查器今天每道题都要做的事。

#### 「声明式」vs「命令式」

- 命令式：告诉机器**怎么做**。`mkdir /data`、`echo x >> file`。跑第二次时，它不管现状，照做不误 → 报错或重复。
- 声明式：告诉机器**最终要什么样**。「/data 必须是个目录」。模块会先检查现状，已经是这样就什么都不做（报 `ok`），不是才去改（报 `changed`）。

Ansible 的绝大部分模块都是声明式的，**天生幂等**。`shell` 和 `command` 是例外，它们就是「执行一条命令」，Ansible 根本不知道这条命令改没改东西，所以**默认每次都报 `changed`**。

---

### 3.2 天生幂等的模块：file 和 copy（复习 + 补充）

#### file 模块：管目录 / 文件属性

```yaml
- name: Ensure app directory exists          # ① task 的名字，随便写，给人看的
  ansible.builtin.file:                      # ② 用 file 模块（FQCN 全名写法）
    path: "{{ playbook_dir }}/sandbox/app"   # ③ 目标路径
    state: directory                         # ④ 目标状态：这里必须是一个目录
    mode: "0755"                             # ⑤ 权限 rwxr-xr-x
```

逐行解释：

- ③ `{{ playbook_dir }}`：Ansible 自带的变量，值 = 这个 yml 文件所在的目录。今天照抄即可，第 5 课详讲变量。路径以 `{{` 开头时，**整个值必须用双引号包起来**，否则 YAML 会把 `{` 当成字典，直接报语法错。
- ④ `state` 的常用值：
  - `directory`：确保是目录（不存在就建，**父目录不存在也一起建**，相当于 `mkdir -p`）
  - `absent`：确保不存在（删掉）
  - `file`：确保是个已存在的文件（不存在就报错，不会帮你建）
  - `touch`：建空文件。⚠️ 但它每次都会更新时间戳 → 每次都报 changed，所以**不要用 touch 来「确保文件存在」**。
- ⑤ `mode` 一定写成**带引号的四位数** `"0755"`。原因见「常见坑」第 1 条。

#### copy 模块：把内容/文件放到目标位置

写法 A：直接写内容（`content:`）

```yaml
- name: Write app.conf
  ansible.builtin.copy:
    dest: "{{ playbook_dir }}/sandbox/app/app.conf"   # 目标文件
    content: |                                       # | 表示下面几行原样保留换行
      name=demo
      port=8080
    mode: "0644"                                     # rw-r--r--
```

写法 B：复制一个现成的文件（`src:`）

```yaml
- name: Deploy index.html
  ansible.builtin.copy:
    src: index.html                                  # 只写文件名
    dest: "{{ playbook_dir }}/sandbox/site/index.html"
    mode: "0644"
```

- `src:` 写相对路径时，Ansible 会**自动去 playbook 旁边的 `files/` 文件夹里找**。所以 `src: index.html` 实际找的是 `files/index.html`。这是 Ansible 的固定约定，第 9 课的 role 里也是这样。
- copy 为什么幂等：它会先比较源文件和目标文件的校验和（checksum），一样就报 `ok`，不一样才覆盖并报 `changed`。

---

### 3.3 新模块：lineinfile —— 「确保文件里有这一行」

工作里最常见的需求：改配置文件里的**某一行**，而不是整个文件覆盖掉（文件里还有别人管的其他行）。这就是 `lineinfile`。

```yaml
- name: Ensure MAX_CONN is 100
  ansible.builtin.lineinfile:
    path: "{{ playbook_dir }}/sandbox/app/runtime.env"  # ① 要改的文件
    regexp: "^MAX_CONN="                               # ② 用正则找「旧的那一行」
    line: "MAX_CONN=100"                               # ③ 那一行最终应该长这样
    create: true                                       # ④ 文件不存在就新建
    mode: "0644"                                       # ⑤ 新建时的权限
```

它的逻辑（务必看懂）：

1. 用 ② 的 `regexp` 在文件里找匹配的行。
2. **找到了** → 把它替换成 ③ 的 `line`。如果本来就一模一样 → 什么都不做，报 `ok`。
3. **没找到** → 在文件末尾追加 ③ 的 `line`，报 `changed`。
4. 文件不存在：`create: true` 就新建；`create: false`（默认）就报错。

几个例子，假设 task 是上面那个：

| 运行前文件内容 | 运行后 | 状态 |
|---|---|---|
| （文件不存在） | `MAX_CONN=100` | changed |
| `MAX_CONN=100` | 不变 | ok |
| `MAX_CONN=10`<br>`DEBUG=false` | `MAX_CONN=100`<br>`DEBUG=false` | changed（原地改，DEBUG 那行不动） |

**正则只需要会一个符号：`^` 表示「行首」。** `"^MAX_CONN="` 的意思是「以 `MAX_CONN=` 开头的行」。

- 为什么要加 `^`：不加的话，`# 注释里提到 MAX_CONN=` 这种行也会被匹配上，被你改掉。
- 为什么写到 `=` 为止、不写值：因为你要匹配的是「不管当前值是多少的那一行」。如果写成 `"^MAX_CONN=100"`，当文件里是 `MAX_CONN=10` 时就匹配不到 → 走第 3 步追加 → 文件里出现两行 MAX_CONN。练习 1 的检查器专门测这个。

对比命令式的错误写法：

```yaml
- ansible.builtin.shell: echo "MAX_CONN=100" >> runtime.env   # ❌ 跑几次就多几行
```

---

### 3.4 command / shell：什么时候能用、怎么让它们「讲实话」

#### command 和 shell 的区别

| | `ansible.builtin.command` | `ansible.builtin.shell` |
|---|---|---|
| 怎么执行 | 直接执行程序，**不经过 shell** | 交给 `/bin/sh` 执行 |
| 支持 `\|` `>` `>>` `&&` `$HOME` 这些 | ❌ 不支持（会被当成普通参数） | ✅ 支持 |
| 安全性 | 更安全（不会被变量里的特殊字符注入） | 有注入风险 |

**规则：能用专门模块就用模块；必须执行命令时优先 command；只有确实需要管道/重定向才用 shell。**

#### 它们为什么不幂等

Ansible 不知道你的命令做了什么，所以：**默认每次都报 changed**；而且每次都真的会执行（有的命令第二次执行会报错，比如生成已存在的密钥）。

有两种合法场景要用 command，各有一个解决办法：

**场景 A：只读命令（只是查看，不改任何东西）→ `changed_when: false`**

```yaml
- name: Show OS kernel name (read-only)
  ansible.builtin.command: uname -s      # 模块名后面直接写命令
  changed_when: false                    # 告诉 Ansible：这个 task 永远不算改了东西
```

- `changed_when` 是 **task 级别**的参数，缩进和 `ansible.builtin.command` **对齐**（同一层），不是写在命令下面。
- ⚠️ 只能给**真的只读**的命令用。给会改东西的 task 加 `changed_when: false` 是在撒谎——机器真的被改了，报告却说没改，审计和排障时会坑死人。

**场景 B：一次性初始化（只该跑一次）→ `creates:`**

```yaml
- name: Generate deploy key (one-time init)
  ansible.builtin.command:                         # 注意：冒号后面换行了
    cmd: ssh-keygen -t ed25519 -N "" -q -f "{{ playbook_dir }}/sandbox/deploy_key"
    creates: "{{ playbook_dir }}/sandbox/deploy_key"
```

逐行解释：

- 要加 `creates:` 时，命令不能再直接写在 `command:` 后面了，要换成**参数写法**：`command:` 后面换行，命令放进 `cmd:`，和 `creates:` 并列（都比 `command:` 多缩进 2 格）。
- `creates: 路径` 的意思是：**如果这个路径已经存在，就跳过整个命令**（报 `ok`）。路径填「这条命令会生成的那个文件」。
- 反过来还有 `removes: 路径`：路径**存在时才执行**（适合「有残留文件才清理」的命令）。了解即可。
- ssh-keygen 参数（了解即可）：`-t ed25519` 密钥类型，`-N ""` 空密码，`-q` 安静模式，`-f` 输出文件路径。

两种写法的缩进对比，看清楚：

```yaml
# 写法 1：命令直接跟在模块名后面（不需要额外参数时）
      ansible.builtin.command: uname -s
      changed_when: false            ← task 级参数，和模块名对齐

# 写法 2：参数写法（需要 creates / removes 时）
      ansible.builtin.command:
        cmd: ssh-keygen ...          ← 模块参数，比模块名多缩进 2 格
        creates: /path/to/key        ← 模块参数，和 cmd 对齐
```

---

### 3.5 配置漂移（configuration drift）

机器被人手动改过、和 playbook 描述的状态不一致了，这就叫**配置漂移**。幂等的 playbook 有一个巨大的好处：**它同时就是一个「自动纠偏器」**——再跑一次，只有被改坏的地方报 `changed`，其余全是 `ok`。

所以今天检查器在你连跑两次之后，还会故意「搞破坏」（改配置、删文件），然后再跑一次，看你的 playbook 是不是**只修了被改坏的那几处**。`changed` 的数字必须正好等于被改坏的处数。

---

### 3.6 怎么运行

在 `devops-drills` 仓库根目录：

```bash
cd day23-ansible-idempotency
ansible-playbook -i inventory.ini ex1_fill.yml     # 第一次
ansible-playbook -i inventory.ini ex1_fill.yml     # 第二次：看最后 PLAY RECAP 的 changed= 是不是 0
bash check.sh 1                                    # 检查练习 1（不带数字 = 检查全部）
```

- 想重来：`rm -rf sandbox/ex1`（check.sh 每次检查前也会自动清掉对应的 sandbox）。
- 检查器的完整 ansible 输出存在 `sandbox/.check-logs/` 里，失败时可以打开看。

---

## 4. 练习清单

| 题 | 文件 | 类型 | 你要做的 |
|---|---|---|---|
| 1 | `ex1_fill.yml` | 填空 | 5 处 `"__TODO__"`，每处 1 个值：file 的 state、copy 的 mode、lineinfile 的 create / regexp / line |
| 2 | `ex2_fix.yml` | 改错 | 4 个 bug 都已标注位置和类型：2 个 shell 换成正确模块；1 个只读命令加 changed_when；1 个初始化命令加 creates |
| 3 | `ex3_site.yml` | 小实战 | 骨架给了 4 个 task 的 name，你写模块和参数（约 12–15 行），要通过「连跑两次 + 搞破坏后精准修复」的检查 |

**占位符说明（重要）：**

- `"__TODO__"` 是占位符，要**连同两边双引号一起**删掉，换成你的值。
- 文件里 `# TODO ...` 这种以 `#` 开头的是注释，是给你看的说明，可以留着也可以删，不影响检查。
- 题目要求里写的 `MAX_CONN=100`、`LOG_LEVEL=info`、`listen=8080`、`"0644"` 都是**原样要写进去的文字**。

---

## 5. 常见坑

1. **mode 不加引号。** `mode: 644`（没引号、没 0）会被 YAML 当成十进制数 644，转成八进制是 `1204`，权限完全错乱。`mode: 0644`（没引号）YAML 会当八进制，侥幸能用，但 ansible-lint 会报。**永远写 `mode: "0644"`**，检查器只认结果对不对，但养成好习惯。
2. **`{{ }}` 开头的值不加双引号。** `path: {{ playbook_dir }}/x` 会直接 YAML 报错。只要值以 `{{` 开头，整个值用双引号包起来。
3. **lineinfile 的 regexp 写死了值。** `regexp: "^MAX_CONN=100"` 在文件里是 `MAX_CONN=10` 时匹配不到，结果是追加出第二行。regexp 只写到「不会变的那部分」为止。
4. **`changed_when` / `creates` 缩进放错层。** `changed_when` 是 task 级参数，和模块名对齐；`creates` 是 command 模块的参数，要放在 `command:` 下面、和 `cmd:` 对齐。放错层要么语法错，要么 Ansible 报「不支持的参数」。
5. **两个 task 管同一个东西。** 比如先用 copy 写整个文件 `MAX_CONN=10`，再用 lineinfile 改成 100——每次运行 copy 改回 10，lineinfile 再改成 100，永远 `changed=2`，单独看每个 task 都「幂等」，合起来却不是。一个文件（或一行）只能有一个 task 负责。

---

做完后：

```bash
git add day23-ansible-idempotency
git commit -m "day23 ansible idempotency"
git push
```
