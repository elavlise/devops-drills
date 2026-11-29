# Day 1/90 · Linux 第 1/15 课 · 文件系统层级与导航（绝对/相对路径）

预计用时：45–60 分钟（今天是第一天，环境准备另算 30–60 分钟，主要花在下载上）。

---

## 为什么要学

凌晨两点告警响了，你 ssh 进一台从没见过的 Linux 服务器。你第一件事不是写代码，而是**找东西**：配置在哪（`/etc`）、日志在哪（`/var/log`）、程序装在哪（`/usr/bin` 还是 `/opt`）。不认识目录地图的人，在这一步就会卡十分钟。

之后每一门课——写 Dockerfile 的 `COPY` 和 `WORKDIR`、Terraform 的 `path.module`、Ansible 的 `dest:`、CI 里 `working-directory:`——全都在跟路径打交道。路径写错是 DevOps 新人最常见、也最丢人的 bug。今天把地基打牢。

---

## 0. 环境准备（只有 Day 1 有）

全部在 Mac 的终端（zsh）里执行。每一步后面都有**验证命令**，验证不过不要往下走。

### 0.1 Homebrew（Mac 的包管理器）

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

装完后安装脚本最后会提示你执行两行 `echo ... >> ~/.zprofile` 和 `eval ...`（Apple 芯片的 Mac 必须做，否则找不到 `brew`）。**照它屏幕上打印的原样执行**。

验证：

```bash
brew --version        # 打印 Homebrew 4.x.x 之类就对了
brew doctor           # 最后显示 "Your system is ready to brew." 最好；有 warning 先读一读
```

### 0.2 Docker 引擎：OrbStack 或 Docker Desktop 二选一

两者都提供 `docker` 命令，后面所有课程用法完全一样。**只装一个**，装两个会抢 `docker` 命令和 socket。

| | OrbStack | Docker Desktop |
|---|---|---|
| 资源占用 | 轻，启动快（几秒），省电省内存 | 重，后台常驻一个 Linux 虚拟机 |
| 费用 | 个人非商用免费；商业用途要付费 | 个人/小公司（<250 人且年收入 <1000 万美元）免费；更大的公司商用要付费订阅 |
| 生态 | 只有 Mac | Mac/Windows/Linux 都有，公司里最常见，文档最多 |
| 建议 | 个人 Mac 学习首选 | 想和公司环境保持一致就选它 |

二选一安装：

```bash
brew install --cask orbstack
# 或者
brew install --cask docker-desktop
```

装完**打开一次这个 App**（在「应用程序」里双击），等它提示引擎已启动。

验证：

```bash
docker version                      # 必须同时看到 Client 和 Server 两段；只有 Client 说明引擎没启动
docker run --rm hello-world         # 打印 "Hello from Docker!" 就对了
docker run --rm ubuntu:24.04 cat /etc/os-release   # 看到 Ubuntu 24.04，今天的练习就靠它
```

### 0.3 课程要用的全部命令行工具

```bash
# Terraform：用 HashiCorp 官方 tap（Homebrew 核心库里的 terraform 因许可证变更不再更新）
brew tap hashicorp/tap
brew install hashicorp/tap/terraform

# Ansible 和它的 lint 工具
brew install ansible ansible-lint

# 各种 lint / 扫描工具
brew install shellcheck hadolint actionlint tflint trivy

# PowerShell（现在在 Homebrew 核心库里是 formula；旧的 --cask powershell 已弃用，别用）
brew install powershell

# GitHub 官方命令行（用来一条命令建仓库并推送；不想装也行，见 0.5 的网页方式）
brew install gh
```

验证（每行都要打印出版本号，任何一行报 `command not found` 就回去重装那一个）：

```bash
terraform version
ansible --version
ansible-lint --version
shellcheck --version
hadolint --version
actionlint --version
tflint --version
trivy --version
pwsh --version
gh --version
```

### 0.4 建 `devops-drills` 仓库

```bash
mkdir -p ~/devops-drills          # -p：已存在也不报错
cd ~/devops-drills
git init -b main                  # 初始化仓库，默认分支叫 main

# 写一个 README 和一个 .gitignore（防止把 Terraform 状态、密钥这类东西传上 GitHub）
printf '# devops-drills\n\n90 天 DevOps 手写能力训练营。\n' > README.md
cat > .gitignore <<'EOF'
.DS_Store
# Terraform
.terraform/
*.tfstate
*.tfstate.*
crash.log
# Ansible vault 密码文件
.vault_pass*
# 环境变量文件
.env
EOF

git add README.md .gitignore
git commit -m "init devops-drills"
```

验证：

```bash
git log --oneline     # 看到一条 "init devops-drills"
git status            # 显示 "nothing to commit, working tree clean"
```

### 0.5 推送到 GitHub（仓库必须是 **public**：公开仓库的 GitHub Actions 免费，CI/CD 课要用）

方式 A（推荐，用 gh）：

```bash
gh auth login                       # 选 GitHub.com → HTTPS → 用浏览器登录，跟着提示走
gh repo create devops-drills --public --source=. --remote=origin --push
```

方式 B（网页）：在 github.com 右上角 `+` → New repository → 名字 `devops-drills`、选 Public、**不要**勾选 "Add a README"（本地已经有了），创建后执行：

```bash
git remote add origin https://github.com/<你的用户名>/devops-drills.git
git push -u origin main
```

验证：

```bash
git remote -v                 # 看到 origin 指向你的 GitHub 仓库
gh repo view --web            # 浏览器打开仓库页面，能看到 README（方式 B 就自己去网页刷新）
```

### 0.6 放今天的课程文件

```bash
cd ~/devops-drills
unzip ~/Downloads/day01-linux-filesystem.zip     # 解压出 day01-linux-filesystem/ 文件夹
ls day01-linux-filesystem                         # 看到 README.md、ex01~ex05、check.sh、SOLUTION_做完再看.md
```

---

## 1. 知识点详解

### 1.1 先进练习场：今天所有命令都在 Ubuntu 容器里敲

Mac 不是 Linux：Mac 的家目录在 `/Users`，没有 `/proc`，很多命令选项也不一样。我们不碰 Mac 系统，起一个一次性的 Ubuntu：

```bash
cd ~/devops-drills/day01-linux-filesystem
docker run -it --rm -v "$PWD":/work -w /work ubuntu:24.04 bash
```

逐个解释：

- `docker run`：用一个镜像启动一个容器。
- `-it`：`-i` 保持输入、`-t` 分配终端——合起来就是「给我一个能交互的命令行」。
- `--rm`：退出后自动删掉这个容器。你在容器里搞坏什么都无所谓，下次又是干净的。
- `-v "$PWD":/work`：把 Mac 上的当前目录挂到容器里的 `/work`。你在 Zed 里改文件，容器里立刻能看到。`$PWD` 加双引号，防止路径里有空格时被拆开。
- `-w /work`：进容器后的起始目录是 `/work`。
- `ubuntu:24.04`：镜像名:版本号。
- `bash`：容器里运行的程序。

提示符变成 `root@xxxx:/work#` 就说明进去了。`exit` 或 `Ctrl-D` 退出。

### 1.2 目录树：Linux 只有一棵树，根叫 `/`

Windows 有 C 盘 D 盘；Linux 只有一棵树，所有东西（包括别的硬盘、U 盘）都挂在这棵树上的某个位置。最顶上叫**根目录**，写作 `/`。

```bash
ls /
```

你会看到这些目录。这份「地图」叫 **FHS（Filesystem Hierarchy Standard，文件系统层级标准）**，几乎所有 Linux 发行版都遵守：

| 目录 | 放什么 | 工作中什么时候去 |
|---|---|---|
| `/etc` | 系统级**配置文件**（纯文本） | 改 ssh、nginx、cron 配置：`/etc/ssh/sshd_config`、`/etc/nginx/` |
| `/var` | **会变化的数据**（variable） | 下面最重要的是 `/var/log`（日志）、`/var/lib`（服务的数据，比如 docker、数据库） |
| `/var/log` | 日志 | 排障第一站 |
| `/home` | 普通用户的家目录，每人一个：`/home/alice` | 找某个用户的文件、ssh 公钥 `/home/alice/.ssh/` |
| `/root` | **root 用户**的家目录（不在 /home 下） | 用 root 登录时 `~` 就是它 |
| `/usr/bin` | 绝大多数**普通命令**程序（ls、cat、grep、git） | 查某个命令装在哪 |
| `/usr/sbin` | **系统管理**命令（useradd、ip、sshd） | 同上，管理类 |
| `/usr/local` | 管理员手动编译/安装、不归 apt 管的软件 | 自己装的工具常在 `/usr/local/bin` |
| `/opt` | 第三方整包软件，一个软件一个目录：`/opt/myapp` | 公司自研程序、商业软件常放这 |
| `/tmp` | 临时文件，所有人可写，重启可能被清空 | 放一次性的东西，**别放重要数据** |
| `/dev` | 设备文件：硬盘 `/dev/sda`、黑洞 `/dev/null` | 第 4 课重定向会用 `/dev/null` |
| `/proc` | 内核在内存里虚拟出的进程和系统信息，不占磁盘 | `/proc/<PID>/` 看进程，`/proc/cpuinfo` 看 CPU |
| `/srv` | 本机对外提供服务的数据（网站文件等） | 有的团队把网站放这 |
| `/boot` | 内核与启动文件 | 容器里基本是空的，别乱动 |

自己去看一眼（在容器里）：

```bash
ls /etc | head          # /etc 下面的前 10 项（head 下节课讲，先照抄）
ls /var/log
ls /proc | head         # 一堆数字，每个数字是一个进程号
cat /proc/1/cmdline; echo   # 1 号进程是什么命令（容器里就是 bash）
```

**冷知识（今天要考）**：在 Ubuntu 24.04 里，`/bin` 不是真目录，而是指向 `usr/bin` 的**符号链接**（快捷方式），`/sbin` → `usr/sbin`、`/lib` → `usr/lib` 同理。这叫 "usr merge"。看一下：

```bash
ls -ld /bin             # 输出类似 lrwxrwxrwx ... /bin -> usr/bin
```

- `-l`：长格式，显示权限、大小、时间。开头的 `l` 表示这是个链接（link）。
- `-d`：列出这个目录**本身**，而不是进去列它的内容。

### 1.3 `pwd`：我在哪

```bash
pwd
# /work
```

`pwd` = print working directory，打印当前工作目录。你执行的每条命令都「站」在某个目录里，相对路径就是从这里出发算的。

`pwd` 有两种模式：

```bash
cd /bin
pwd         # /bin       —— 逻辑路径（-L，默认）：你是「怎么走进来的」
pwd -P      # /usr/bin   —— 物理路径（-P）：把符号链接解析掉之后「真实在哪」
```

排查「为什么我改了这个目录里的文件，另一个地方也变了」时，`pwd -P` 能告诉你真相：它们本来就是同一个目录。

### 1.4 绝对路径 vs 相对路径（今天的核心）

- **绝对路径**：以 `/` 开头，从根出发的完整路径。不管你现在站在哪，它指向的都是同一个地方。
  `/var/log/nginx/access.log`
- **相对路径**：**不**以 `/` 开头，从**当前目录**出发。你站的位置一变，它指向的地方就变了。
  `nginx/access.log`（只有当你站在 `/var/log` 时才等于上面那个）

几个特殊符号：

| 写法 | 含义 | 例子（假设当前在 `/var/log/nginx`） |
|---|---|---|
| `.` | 当前目录 | `./access.log` = `/var/log/nginx/access.log` |
| `..` | 上一级目录 | `..` = `/var/log`；`../..` = `/var` |
| `~` | 当前用户的家目录（shell 展开成 `$HOME`） | root 下 `~` = `/root`；`~/.ssh` = `/root/.ssh` |
| `-` | （只在 `cd` 里）上一次所在的目录 | 两个目录之间来回切 |

`..` 可以接着往下走：从 `/var/log/nginx` 去 `/var/lib/docker`，就是 `../../lib/docker`——先上两级到 `/var`，再往下进 `lib/docker`。

**手算相对路径的方法**（练习 3 要用）：
1. 把起点和终点都写成绝对路径，找出它们**共同的最长前缀**。
   起点 `/srv/app/releases/v2`，终点 `/srv/app/shared/config`，共同前缀 `/srv/app`。
2. 起点比前缀多几层，就写几个 `..`：`releases/v2` 是 2 层 → `../..`
3. 再接上终点比前缀多出来的部分：`shared/config`
4. 合起来：`../../shared/config`

**什么时候用哪种**：
- 写脚本、配置文件、cron、systemd：**一律优先绝对路径**。因为脚本被谁、从哪个目录调用你控制不了，相对路径会跟着调用者的位置漂移——这是生产事故的常见来源。
- 项目内部互相引用（比如 Dockerfile 里 `COPY ./src`、Terraform 里引用同仓库的模块）：用相对路径，这样整个仓库搬到哪都能用。前提是你清楚「相对于谁」。

### 1.5 `cd`：移动

```bash
cd /var/log      # 绝对路径：去 /var/log
cd nginx         # 相对路径：从 /var/log 去 /var/log/nginx（容器里不存在会报错，正常）
cd ..            # 上一级
cd ../lib        # 先上一级，再进 lib
cd ~             # 回家；单独一个 cd 也是回家
cd -             # 回到上一次所在目录，并且会把那个目录打印出来
```

`cd -` 的原理：shell 每次 `cd` 前，把旧位置记到环境变量 `OLDPWD` 里。`cd -` 就是 `cd "$OLDPWD"` 再顺手打印一下。

```bash
cd /etc
cd /var/log
cd -          # 打印 /etc，并回到 /etc
cd -          # 打印 /var/log，并回到 /var/log
```

目录名里有空格要加引号：`cd "/tmp/my dir"`。不加引号的话 shell 会把它拆成两个参数，`cd` 会报错。

### 1.6 `ls`：看看这里有什么

```bash
ls                # 当前目录下的文件名
ls /etc/skel      # 什么都没显示？因为里面全是隐藏文件
ls -a /etc/skel   # 显示全部，包括 . 和 ..
ls -A /etc/skel   # 显示全部，但不显示 . 和 ..（almost all）
ls -l /etc        # 长格式：权限、所有者、大小、修改时间
ls -lh /var/log   # -h：大小显示成 4.0K、12M 这种人能读的格式
ls -1 /etc        # 一行一个（数字 1）
ls -ld /tmp       # 看 /tmp 这个目录本身的信息
```

- **隐藏文件**：Linux 里文件名以 `.` 开头就是隐藏的，没有别的「隐藏属性」。配置文件常用这个约定：`~/.bashrc`、`~/.ssh/`、`.gitignore`。
- `/etc/skel` 是「新用户家目录的模板」：`useradd -m` 建新用户时会把它里面的东西复制过去（第 6 课会用到）。
- 选项可以合并：`ls -l -a -h` = `ls -lah`。

### 1.7 命令本身住在哪：`command -v`、`readlink -f`、`realpath`

你敲 `ls` 时，shell 会按环境变量 `PATH` 里列出的目录顺序，一个个找叫 `ls` 的可执行文件（`PATH` 第 14 课细讲）。查它最终找到的是哪个：

```bash
command -v ls       # /usr/bin/ls
command -v cd       # cd —— cd 是 shell 内置命令，没有对应的文件
type ls             # ls is /usr/bin/ls（type 给人看的说明更详细）
```

为什么用 `command -v` 而不是 `which`：`command -v` 是 POSIX 标准、shell 内置，所有系统行为一致；`which` 是个外部程序，不同系统实现不同，有的系统甚至没装。**写脚本用 `command -v`**。

解析符号链接 / 把相对路径变成绝对路径：

```bash
readlink /bin        # usr/bin   —— 只读一层，原样输出链接里写的内容（可能是相对的）
readlink -f /bin     # /usr/bin  —— -f：一路解析到底，输出绝对路径
realpath ../etc      # 把相对路径换算成绝对路径（站在 /work 时输出 /etc）
```

---

## 2. 今天的练习

| 文件 | 内容 | 类型 |
|---|---|---|
| `ex01_fhs.txt` | 填目录地图 | 填空 |
| `ex02_navigate.sh` | 用 cd/pwd 按规定方式走一圈；第一行是错的，要改 | 改错 + 补全 |
| `ex03_relative.txt` | 手算 6 道相对路径 | 填空 |
| `ex04_where.sh` | 找命令位置、解析符号链接、列隐藏文件、逻辑 vs 物理路径 | 补全 |
| `ex05_rescue.sh` | **小实战**：模拟 on-call，在「陌生服务器」上只用相对路径找到日志和配置 | 补全 |

做法（和 rustlings 一样）：
1. 用 Zed 打开 `~/devops-drills`，逐个打开练习文件，读文件顶部的注释——题目要求都在里面。
2. 在容器里试命令，确认懂了再写进文件。**手敲，别复制粘贴**——今天的目的就是让手指记住。
3. 做完一题，删掉那题文件里的 `# I AM NOT DONE` 这一行，跑检查。
4. 有 ✗ 就看下面的原因，改完再跑，直到 5/5。

### 怎么运行检查

在 **Mac 终端**里（推荐，它会自己起容器）：

```bash
cd ~/devops-drills/day01-linux-filesystem
bash check.sh
```

或者已经在容器里了：

```bash
bash check.sh
```

`check.sh` 会：检查你没有用 `echo` 作弊、没有违反「绝对/相对路径」的规定，然后真的运行你的脚本，把输出和标准答案逐行比较；`ex03` 会把「起点 + 你的相对路径」真实解析一遍，看是否落在目标上。失败时会打印差异：`<` 开头的是期望输出，`>` 开头的是你的输出。

做完全部之前**不要**打开 `SOLUTION_做完再看.md`。

---

## 3. 常见坑

1. **把相对路径当绝对路径用**：`cd var/log` 和 `cd /var/log` 只差一个 `/`，前者只有站在 `/` 时才对。脚本里一旦起点变了就挂，而且报错信息只是一句 `No such file or directory`，很难一眼看出来。
2. **以为 `~` 到处都能用**：`~` 是 shell 帮你展开的。放在引号里 `"~/.ssh"` 就**不会**展开，变成一个名叫 `~` 的目录；很多配置文件（systemd unit、部分程序的配置）也不认 `~`。需要家目录时，脚本里写 `"$HOME/.ssh"`，配置文件里写绝对路径。
3. **`cd -` 后面又写了 `pwd`**：`cd -` 自己已经打印了一次，再 `pwd` 就打印两次。
4. **用 Mac 的习惯想 Linux**：Mac 是 `/Users/你`，Linux 是 `/home/你`，root 是 `/root`。Mac 上没有 `/proc`，`ls`、`sed`、`readlink` 的选项也和 Linux 有差别——所以 Linux 课一律在容器里练。
5. **路径不加引号**：`cd $DIR` 在 `DIR` 含空格时会被拆成多个参数。养成习惯：变量一律写 `"$DIR"`。

---

## 4. 做完之后

```bash
cd ~/devops-drills
git add day01-linux-filesystem
git commit -m "day01 linux filesystem"
git push
```
