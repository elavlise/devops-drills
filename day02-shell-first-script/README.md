# Day 2/90 · Shell 脚本 第 1/15 课 · 第一个 Bash 脚本（shebang、set -euo pipefail、变量、引号）

预计用时：45–60 分钟（读教程 20 分钟，做题 25–40 分钟）

---

## 一、为什么要学

Cloud DevOps 的日常里到处是 Bash：CI 流水线的每个 `run:` 步骤、Docker 镜像的 `ENTRYPOINT` 启动脚本、云主机的初始化脚本（cloud-init / Azure Custom Script Extension），本质上都是 Bash。
这些脚本出事故，十有八九是两个原因：**一条命令失败了，脚本却继续往下跑**；或者**变量没加引号，被空格拆成了两半**。
2015 年 Steam 的 Linux 客户端里有一行 `rm -rf "$STEAMROOT/"*`，变量 `STEAMROOT` 意外为空，这一行就变成了 `rm -rf /*`，把用户整台机器上能删的文件全删了。
今天这一课学的东西——严格模式、变量、引号——就是防这类事故的第一道防线。

---

## 二、知识点详解

### 0. 先确认你的 Bash 版本（macOS 特有的坑）

macOS 的终端默认是 **zsh**，但我们写的是 **Bash** 脚本。两者是不同的 shell，语法大部分相同，但细节不一样。

macOS 自带的 `/bin/bash` 是 2007 年的 **3.2 版**（因为许可证原因苹果一直没升级）。服务器和 CI 上的 Bash 是 5.x。建议装一个新版：

```bash
brew install bash
```

验证：

```bash
bash --version      # 第一行应是 GNU bash, version 5.x
which -a bash       # 应先列出 /opt/homebrew/bin/bash（Intel Mac 是 /usr/local/bin/bash），再列出 /bin/bash
```

不需要把登录 shell 改成 bash，你平时继续用 zsh。脚本靠第一行的 shebang 决定用谁来跑（下面讲）。
今天的练习和 `check.sh` 在 3.2 和 5.x 上都能跑。

---

### 1. 脚本是什么，怎么运行

脚本就是一个文本文件，里面按顺序写着你本来会在终端里一条条敲的命令。

最小的例子，新建 `hi.sh`：

```bash
#!/usr/bin/env bash
set -euo pipefail

printf 'hi\n'
```

运行它有两种方式：

```bash
bash hi.sh      # 方式 1：明确告诉 bash「去执行这个文件」，不需要执行权限
./hi.sh         # 方式 2：直接运行文件，需要执行权限 + 第一行的 shebang
```

方式 2 第一次会报 `permission denied`，因为新建的文件默认没有执行权限：

```bash
ls -l hi.sh            # -rw-r--r--   ← 没有 x
chmod +x hi.sh         # 加上执行权限（x = execute）
ls -l hi.sh            # -rwxr-xr-x   ← 有了
./hi.sh                # hi
```

逐个解释：
- `ls -l` 显示权限。`r` 读、`w` 写、`x` 执行。三组分别是：文件主人、同组用户、其他人。
- `chmod +x` 给三组都加上执行权限。权限的细节在 Linux 第 5 课讲。
- `./hi.sh` 里的 `./` 意思是「当前目录下的」。不写 `./`，shell 只会去 `PATH` 里的目录找命令，找不到当前目录的文件，这是有意的安全设计。

**生产习惯**：会被反复调用的脚本，都要有 shebang 和执行权限，用 `./script.sh` 或完整路径运行。git 会记录执行权限位，提交之后别人 clone 下来也能直接运行。

---

### 2. shebang：第一行的 `#!`

```bash
#!/usr/bin/env bash
```

- `#!` 读作 "shebang"。当你执行 `./hi.sh`，操作系统内核读文件的前两个字节，看到 `#!`，就用后面写的程序来解释这个文件。
- `/usr/bin/env bash` 的意思是：调用 `env` 程序，让它去 `PATH` 里找到第一个叫 `bash` 的程序来执行。
- 对 Bash 来说，以 `#` 开头的行是注释，所以 shebang 这一行不会被当成命令执行。

**它必须是文件的第 1 行，第 1 个字符就是 `#`**。前面多一个空行或一个注释，shebang 就失效了。

两种常见写法：

| 写法 | 含义 | 什么时候用 |
|---|---|---|
| `#!/usr/bin/env bash` | 用 PATH 里第一个 bash | **默认用这个**。在 Mac 上能用到 Homebrew 的新版 bash，在各种 Linux 上也都能找到 bash |
| `#!/bin/bash` | 写死路径 | 在完全受控、确定 bash 就在 /bin/bash 的服务器上也可以用 |

常见误区：`sh hi.sh` **不等于** `bash hi.sh`。`sh` 在 Ubuntu 上是 `dash`，一个比 bash 简陋得多的 shell。用 `sh` 运行，shebang 会被忽略，`[[ ]]` 这类 bash 语法会直接报错。**Bash 脚本就用 `bash` 或 `./` 运行。**

---

### 3. 严格模式：`set -euo pipefail`

shebang 下面紧跟这一行，每个脚本都要有。它是三个开关：

#### `-e`：任何命令失败（退出码非 0），脚本立即退出

每条命令运行结束都会返回一个**退出码**：0 表示成功，非 0 表示失败。`$?` 保存上一条命令的退出码：

```bash
ls /no/such/dir
printf '%s\n' "$?"     # 打印 1 或 2：失败
```

Bash 的默认行为是：**命令失败了，什么都不管，继续执行下一行**。看这个脚本：

```bash
#!/usr/bin/env bash
cd /data/tmp          # 假如这个目录不存在，cd 失败
rm -rf ./*            # 没有 -e：脚本继续，在「当前目录」里删光所有东西
```

加了 `set -e`，`cd` 失败时脚本立即退出，`rm` 根本不会执行。

`-e` 有已知的例外，**它在下面这些位置不生效**（第 6 课详细讲）：
- `if`、`while` 的条件里：`if grep -q x file; then` —— grep 找不到返回 1，这是正常判断，不该退出
- `&&` 或 `||` 左边：`mkdir dir || true`
- 前面带 `!` 的命令

所以 `-e` 是一张安全网，不是万能的。

#### `-u`：引用没定义过的变量时，报错退出

```bash
#!/usr/bin/env bash
set -u
deploy_dir="/opt/app"
rm -rf "$deplyo_dir/cache"     # 拼错了
```

没有 `-u`：`$deplyo_dir` 是一个从没定义过的变量，展开成空字符串，命令变成 `rm -rf "/cache"`。
有 `-u`：脚本报 `deplyo_dir: unbound variable` 并退出。**拼写错误从「静默删错东西」变成了「当场报错」。**

#### `-o pipefail`：管道里任何一段失败，整个管道就算失败

管道 `a | b` 把 a 的输出交给 b。默认情况下，整个管道的退出码**只看最后一段**：

```bash
false | true
printf '%s\n' "$?"      # 0 —— false 的失败被吞掉了

set -o pipefail
false | true
printf '%s\n' "$?"      # 1 —— 现在能看到失败了
```

真实场景：`curl -s https://example.com/config.json | jq .version`。网络断了，curl 失败，jq 收到空输入。没有 pipefail，失败可能被吞掉，脚本拿着空值继续部署。

#### 三个合起来

```bash
set -euo pipefail
```

就是 `set -e`、`set -u`、`set -o pipefail` 的合并写法。**所有新脚本的第二行都写它。**

---

### 4. 变量

#### 赋值：等号两边不能有空格

```bash
app_name="web-api"      # 正确
app_name = "web-api"    # 错误！
```

第二行 Bash 的理解是：运行一个叫 `app_name` 的命令，传给它两个参数 `=` 和 `web-api`。所以报错 `app_name: command not found`。
**这是初学者最常犯的错，没有之一。**

#### 引用：`$name` 和 `${name}`

```bash
version="1.4.2"
printf '%s\n' "$version"            # 1.4.2
printf '%s\n' "${version}"          # 1.4.2，和上面一样
printf '%s\n' "v$version-beta"      # v1.4.2-beta，因为 - 不能出现在变量名里，Bash 知道变量名到哪里结束
printf '%s\n' "$version_beta"       # 错！Bash 以为你要的是变量 version_beta
printf '%s\n' "${version}_beta"     # 1.4.2_beta，花括号明确划出变量名的边界
```

规则：变量名由字母、数字、下划线组成。**变量后面紧跟着这三类字符时，必须用 `${}`。** 很多团队干脆规定拼接时一律用 `${}`，省得判断。

#### 命名约定

- **小写**（`app_name`、`out_dir`）：脚本内部自己用的变量。
- **大写**（`APP_NAME`、`PATH`、`HOME`）：环境变量，也就是从外部传进来的、或要传给子进程的。

为什么要分：如果你在脚本里写 `PATH="./bin"` 想表示「我的 bin 路径」，你刚刚覆盖了系统的 PATH，之后所有命令都找不到了。小写变量不会和系统变量撞名。

#### `readonly`：常量

```bash
readonly out_dir="./out"
out_dir="/tmp"        # 报错：out_dir: readonly variable
```

赋值后不应再改的值设为 `readonly`，防止后面的代码误改。

**一个坑**：`readonly x="$(某命令)"` 会吞掉命令的失败。原因是 `readonly` 本身也是一条命令，这一行的退出码是 `readonly` 的（永远成功），而不是里面那个命令的，`set -e` 就看不到失败。正确写法是分两步：

```bash
built_by="$(id -un)"      # 第一步：赋值。id 失败的话，set -e 能捕获
readonly built_by         # 第二步：设为只读
```

`local x="$(cmd)"`、`export X="$(cmd)"` 同理（shellcheck 会以 SC2155 提醒你）。

---

### 5. 引号：Shell 里最容易出事故的地方

#### 不加引号会发生什么

```bash
report_dir="monthly reports"
mkdir -p $report_dir       # 没加引号
ls                         # monthly   reports   ← 建出了两个目录！
```

变量展开后，**Bash 会按空格把结果拆成多个单词**（word splitting，单词拆分），然后还会把里面的 `*`、`?` 当通配符去匹配文件名（globbing，通配展开）。所以 `mkdir -p monthly reports` 建了两个目录。

加上双引号：

```bash
mkdir -p "$report_dir"     # 一个目录：monthly reports
```

**铁律：变量展开（`$var`）和命令替换（`$(cmd)`）一律加双引号**，除非你非常清楚自己就是要拆分。

#### 单引号 vs 双引号

| | 双引号 `"..."` | 单引号 `'...'` |
|---|---|---|
| `$var` 会展开吗 | 会 | 不会，原样保留 |
| `$(cmd)` 会执行吗 | 会 | 不会 |
| 会按空格拆分吗 | 不会 | 不会 |
| 用途 | 里面有变量时 | 纯文本、正则表达式、要原样保留 `$` 的时候 |

```bash
name="ops"
printf '%s\n' "hello $name"      # hello ops
printf '%s\n' 'hello $name'      # hello $name
printf '%s\n' "cost: \$5"        # cost: $5   在双引号里用反斜杠 \ 让 $ 不展开
```

单引号里写 `$`，shellcheck 会报 **SC2016**（「单引号里的表达式不会展开，你是不是写错了？」）。如果你**确实就是要原样输出**，在那一行正上方加一行指令告诉 shellcheck 你是故意的：

```bash
# shellcheck disable=SC2016
printf '%s\n' 'Literal: $HOME'
```

这是生产代码里的正规写法：**不是关掉检查，而是逐行声明「此处是有意为之」**，代码审查的人一看就懂。

#### 命令替换 `$(...)`

把一条命令的输出存进变量：

```bash
today="$(date +%F)"            # 2026-11-30
whoami_now="$(id -un)"         # 当前用户名
printf 'Today is %s\n' "$today"
```

- `$( )` 里的命令先执行，它的 stdout（标准输出）替换掉整个 `$( )`。
- 输出末尾的换行会被自动去掉。
- 老写法是反引号 `` `date` ``，**不要用**：不能嵌套、反斜杠规则古怪、和单引号容易看混。

---

### 6. 环境变量的默认值与必填检查

脚本经常从环境变量读配置（CI 里非常普遍）。在 `set -u` 下，直接写 `$LOG_LEVEL`，如果没设置这个变量，脚本就崩了。Bash 提供了「参数展开」语法来处理：

```bash
# 默认值：LOG_LEVEL 没设置或为空 → 用 info
log_level="${LOG_LEVEL:-info}"

# 必填：DEPLOY_TARGET 没设置或为空 → 向 stderr 打印错误信息，脚本以非 0 退出
deploy_target="${DEPLOY_TARGET:?DEPLOY_TARGET is required}"
```

运行效果：

```bash
$ bash demo.sh
demo.sh: line 6: DEPLOY_TARGET: DEPLOY_TARGET is required
$ echo $?
1
```

带冒号和不带冒号的区别：

| 写法 | 变量没设置时 | 变量设置成空字符串 `VAR=` 时 |
|---|---|---|
| `${VAR:-默认}` | 用默认 | **用默认** |
| `${VAR-默认}` | 用默认 | 保持为空 |
| `${VAR:?信息}` | 报错退出 | **报错退出** |
| `${VAR?信息}` | 报错退出 | 不报错，值为空 |

**绝大多数情况你要的是带冒号的版本**：一个空的 `DEPLOY_TARGET` 和没设置一样危险。

Steam 那个事故的修法就是这个语法：

```bash
rm -rf "${STEAMROOT:?}/"*      # STEAMROOT 为空时，脚本当场退出，rm 不会执行
```

**生产习惯：先校验所有必填输入，再做任何有副作用的事（建目录、写文件、调 API）。** 否则脚本跑到一半才发现缺参数，会留下半成品。

在 zsh 里临时给一条命令传环境变量：

```bash
DEPLOY_TARGET=prod-cluster LOG_LEVEL=debug bash demo.sh
```

这种写法只对这一条命令生效，不会留在你的终端里。

---

### 7. 用 `printf`，不用 `echo`

```bash
printf 'Deploying %s v%s\n' "$app_name" "$version"
```

- 第一个参数是**格式字符串**，`%s` 是占位符，按顺序被后面的参数替换。
- `\n` 是换行。printf **不会**自动加换行，要自己写。
- 格式字符串用单引号，变量作为后面的参数传进去。**不要**把变量直接拼进格式字符串（`printf "$msg"`），因为变量里如果有 `%` 就会被当成占位符解释，输出就乱了。

为什么不用 echo：`echo` 在不同 shell、不同系统上对 `-n`、`-e`、反斜杠的处理不一致（macOS 的 sh 和 Linux 的 bash 就不同），变量内容恰好以 `-` 开头时还可能被当成选项。`printf` 的行为在所有系统上一致。交互式终端里随手用 echo 没问题，**写进脚本的输出一律用 printf**。

---

### 8. 写文件：`>` 和 `>>`

```bash
printf 'status=ok\n' > "$dir/summary.txt"     # > 覆盖：文件不存在就新建，存在就清空再写
printf 'line2\n'     >> "$dir/summary.txt"    # >> 追加：写到文件末尾
```

生成配置文件、状态文件时用 `>`，脚本跑多少次结果都一样（这叫**幂等**）。日志才用 `>>`。重定向的完整内容在 Linux 第 4 课。

`mkdir -p` 的 `-p` 有两个作用：父目录不存在时一起建；目录已存在时**不报错**。脚本里建目录基本都用 `-p`，否则第二次运行就因为「目录已存在」而失败了。

---

### 9. shellcheck：Shell 脚本的静态检查

```bash
shellcheck ex02_variables.sh
```

shellcheck 读你的脚本，不运行它，就能指出没加引号、变量拼错、用法过时等问题。每条警告都有编号，比如 SC2086（变量没加引号）。不懂某条就查 `https://www.shellcheck.net/wiki/SC2086`。

**本训练营要求所有脚本 shellcheck 零警告。** Zed 编辑器可以装 shellcheck 扩展，边写边看警告。

---

## 三、练习

| 题 | 文件 | 内容 |
|---|---|---|
| 1 | `ex01_hello.sh` | shebang、严格模式、可执行权限、printf |
| 2 | `ex02_variables.sh` | 修复赋值错误，用 `${}` 拼接变量 |
| 3 | `ex03_quoting.sh` | 带空格的路径、单引号原样输出、命令替换 |
| 4 | `ex04_env_defaults.sh` | `:-` 默认值、`:?` 必填、让 `set -u` 抓拼写错误 |
| 5 | `ex05_release_info.sh` | 小实战：从零写一个生成 release-info.txt 的脚本 |

做法（和 rustlings 一样）：
1. 打开练习文件，读注释里的要求，按 `TODO` 改代码。
2. 改完后删掉文件里的 `# I AM NOT DONE` 这一行。
3. 运行 `./check.sh N`（N 是题号）看结果。✗ 下面会列出失败原因。
4. 5 题全部 ✓ 之后，再打开 `SOLUTION_做完再看.md` 对照。

```bash
cd ~/devops-drills/day02-shell-first-script
./check.sh 1        # 只查第 1 题
./check.sh          # 查全部
```

`check.sh` 需要 shellcheck（Day 1 装过；没装的话：`brew install shellcheck`）。

---

## 四、常见坑

1. **`name = value` 等号两边加空格。** 报错 `name: command not found`。Bash 的赋值必须紧贴：`name=value`。
2. **变量不加双引号。** `mkdir $dir`、`rm -rf $path/*` 在值里有空格或者值为空时会造成严重后果。一律写 `"$dir"`。shellcheck 的 SC2086 专门抓这个。
3. **`$var_suffix` 被当成一个变量。** 变量后面紧跟字母、数字、下划线时要写 `${var}_suffix`。在 `set -u` 下会直接报 unbound variable，没有 `-u` 时会静默变成空字符串。
4. **想展开变量却用了单引号。** `printf '%s\n' 'Hello $name'` 打印的是字面的 `$name`。要展开就用双引号。
5. **用 `sh script.sh` 运行 Bash 脚本，或者 shebang 不在第一行。** 前者会用 dash/POSIX sh 解释，后者让 shebang 失效。始终用 `./script.sh` 或 `bash script.sh`，shebang 必须在第 1 行第 1 个字符。

---

## 五、做完之后

```bash
cd ~/devops-drills
git add day02-shell-first-script
git commit -m "day02 first bash script"
git push
```
