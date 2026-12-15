# Day 13/90 · Linux 第 3/15 课 · 查看与搜索文本（cat / less / head / tail / grep / wc）

预计用时：30–45 分钟

---

## 为什么要学

凌晨 2 点告警：某个 App Service 报 5xx。你 SSH 上 VM（或 `kubectl exec` 进容器），第一件事就是看日志：
最后几行写了什么（`tail`）、实时还在不在报错（`tail -f`）、ERROR 一共多少条（`grep -c`）、
第一条错误出现在哪一行（`grep -n`）、前后发生了什么（`grep -C`）。
这一课的 6 个命令，就是你值班时 80% 的动作。面试里「线上出问题你怎么查日志」几乎必问。

---

## 0. 准备：进容器练习

在 Mac 终端、本课文件夹里：

```bash
docker run -it --rm -v "$PWD":/work -w /work ubuntu:24.04 bash
```

- `-v "$PWD":/work`：把当前文件夹挂进容器的 `/work`，你在 Zed 里改文件，容器里立刻看得到。
- `-w /work`：进去后的当前目录就是 `/work`。
- 进去后 `ls data/` 能看到 `app.log`、`users.csv`、`app.conf` 三个练习数据文件。
- 退出容器：`exit`。

下面所有例子都在容器里、`/work` 目录下运行。

---

## 1. cat —— 把整个文件打到屏幕上

```bash
cat data/users.csv
```

逐行解释：`cat` 读取文件，原样输出全部内容。适合**小文件**（几十行以内）。

```bash
cat -n data/users.csv
```

`-n`：每行前面加行号。

⚠️ 几百 MB 的日志不要 `cat`：会刷屏刷到你什么都看不清。大文件用下面的 `less`、`head`、`tail`、`grep`。

---

## 2. less —— 翻页看大文件（交互式）

ubuntu 镜像为了小，默认没装 less。先照抄这行装上（apt 是 Linux 第 8 课的内容）：

```bash
apt-get update && apt-get install -y less
```

然后：

```bash
less data/app.log
```

进去之后用键盘操作（只记这几个就够用）：

| 按键 | 作用 |
|---|---|
| 空格 / `b` | 向下翻一页 / 向上翻一页 |
| `/ERROR` 回车 | 向下搜索 ERROR |
| `n` / `N` | 跳到下一个 / 上一个匹配 |
| `G` / `g` | 跳到文件末尾 / 开头 |
| `q` | 退出 |

为什么不用 `cat`：`less` 不会一次把整个文件读进来，几 GB 的日志也能秒开。
`less` 是交互式的，所以**不能写进脚本**——脚本里用 `head`/`tail`/`grep`。

---

## 3. head 和 tail —— 看开头 / 看结尾

```bash
head -n 5 data/app.log
```

`head`：输出文件开头。`-n 5`：只要 5 行（不写 `-n` 默认 10 行）。

```bash
tail -n 3 data/app.log
```

`tail`：输出文件结尾。`-n 3`：最后 3 行。

**重点：`tail -n +N` 的 `+` 号含义完全不同**

```bash
tail -n +2 data/users.csv
```

`-n +2` 的意思是「**从第 2 行开始**，一直打印到结尾」，不是「最后 2 行」。
最常见用途：跳过 CSV 的表头那一行。

| 写法 | 意思 |
|---|---|
| `tail -n 2 文件` | 最后 2 行 |
| `tail -n +2 文件` | 从第 2 行到结尾（去掉第 1 行） |

**实时跟踪日志：`tail -f`**

```bash
tail -f /var/log/nginx/access.log
```

`-f`（follow）：打印完最后几行后不退出，文件有新内容就继续打印。按 `Ctrl+C` 退出。
值班时最常用：一边复现问题，一边看日志实时滚。
（`tail -F` 大写：日志被轮转——旧文件改名、新建一个同名文件——之后还能继续跟。生产上更推荐 `-F`，知道就行。）

---

## 4. wc —— 数行数（以及字数、字节数）

```bash
wc -l data/app.log
```

输出：`30 data/app.log`。`-l` = lines，数行数。注意它**带了文件名**。

脚本里我们通常只要那个数字，用这个写法：

```bash
wc -l < data/app.log
```

输出：`30`。

逐个解释：`<` 的意思是「把这个文件的内容，喂给左边命令的标准输入」。
这样 `wc` 只看到一串内容、不知道文件名，所以只输出数字。
（`<` 属于「重定向」，Linux 第 4 课详讲；今天当成固定写法记住：**只要数字就用 `wc -l < 文件`**。）

另外两个参数知道就行：`-w` 数单词，`-c` 数字节。

---

## 5. grep —— 按内容搜索（今天的主角）

### 5.1 基本格式

```bash
grep 'ERROR' data/app.log
```

格式永远是：`grep [参数] '要找的内容' 文件`。**模式在前，文件在后。**
输出：文件里所有包含 `ERROR` 的行。

- 模式用**单引号**包起来：防止 shell 把 `$`、`*`、`|` 这些字符先解释掉。养成习惯。
- 默认**区分大小写**：`ERROR` 匹配不到 `error`。

### 5.2 常用参数（必须背下来，面试和工作都用）

| 参数 | 作用 | 例子 |
|---|---|---|
| `-i` | 忽略大小写 | `grep -i 'timeout' data/app.log` → Timeout、TIMEOUT 都算 |
| `-n` | 每行前加行号 | `grep -n 'ERROR' data/app.log` → `7:2026-12-15T...` |
| `-c` | 只输出匹配的**行数** | `grep -c 'ERROR' data/app.log` → `6` |
| `-v` | 反选：输出**不**匹配的行 | `grep -v 'INFO' data/app.log` → 除了 INFO 以外的行 |
| `-r` | 递归搜整个目录 | `grep -rn 'db_host' /etc/myapp/` |
| `-w` | 整词匹配 | `grep -w 'dev' data/users.csv` → 不会匹配到 `devops` |
| `-E` | 扩展正则，可以用 `\|` 表示「或」 | `grep -E 'ERROR\|WARN' data/app.log` |
| `-A N` / `-B N` / `-C N` | 匹配行之后 / 之前 / 前后各 N 行 | `grep -C 1 'deadlock' data/app.log` |

（表格里的 `\|` 是 Markdown 转义，实际命令里写 `'ERROR|WARN'`。）

参数可以合并：`grep -in 'timeout' 文件` 等于 `grep -i -n 'timeout' 文件`。

`-C` 排障时特别好用：错误行本身往往只说「失败了」，**前一行**才告诉你为什么。

```bash
grep -C 1 'deadlock' data/app.log
```

输出 deadlock 那行以及它前后各 1 行。

### 5.3 两个最常用的正则锚点：`^` 和 `$`

- `^` = 行首。`'^#'` 匹配「以 # 开头」的行。
- `$` = 行尾。`'^$'` 匹配「行首紧接着就是行尾」，也就是**空行**。

经典用法：看一个配置文件里真正生效的配置（去掉注释和空行）：

```bash
grep -v '^#' data/app.conf
```

`-v '^#'`：去掉以 # 开头的行。

为什么必须写 `^`：如果写成 `grep -v '#'`，就是「去掉所有**包含** # 的行」，
`max_conn=200   # tuned 2026-11` 这种「行尾带注释」的生效配置也会被误删。

---

## 6. 管道 `|` —— 把左边的输出交给右边（最小用法）

```bash
grep 'ERROR' data/app.log | tail -n 1
```

逐个解释：
1. `grep 'ERROR' data/app.log` 输出 6 行 ERROR；
2. `|` 把这 6 行**直接交给**右边的命令当输入（不经过屏幕、不存文件）；
3. `tail -n 1` 只留最后 1 行 → 得到「最后一条 ERROR」。

再一个例子，去掉注释行之后再去掉空行：

```bash
grep -v '^#' data/app.conf | grep -v '^$'
```

右边的命令**不写文件名**：它的输入来自管道。今天会用这种「两段」管道就够了，Linux 第 4 课详讲。

---

## 7. grep 的退出码 + set -e：今天最容易撞墙的地方

Shell 第 2 课讲过：命令结束会返回一个退出码，0 = 成功，非 0 = 失败。grep 的约定是：

| 退出码 | 含义 |
|---|---|
| 0 | 找到了至少一行 |
| 1 | **没找到**（不是出错，只是没有匹配） |
| 2 | 真的出错了（文件不存在、参数写错） |

问题来了：脚本开头有 `set -euo pipefail`，`-e` 的意思是「任何命令退出码非 0，脚本立刻退出」。
所以「没找到」也会让脚本当场死掉：

```bash
#!/usr/bin/env bash
set -euo pipefail
grep -c 'FATAL' data/app.log     # 输出 0，但退出码是 1 → 脚本在这里退出
echo "这一行永远不会执行"
```

解决办法：

```bash
grep -c 'FATAL' data/app.log || true
```

逐个解释：`A || B` 的意思是「A 失败了才执行 B」。`true` 是一个什么都不做、退出码永远是 0 的命令。
所以整行的退出码变成 0，`set -e` 不会触发，而 `grep -c` 已经打印的 `0` 照样保留。

⚠️ **不要写 `|| echo 0`**：`grep -c` 没找到时**已经打印了 0**，再 `echo 0` 会输出两个 0。

管道里同理：`set -o pipefail` 让管道里**任何一段**失败都算失败。
`grep 'ERROR' 文件 | tail -n 1` 如果一个 ERROR 都没有，grep 返回 1，整条管道就失败。
所以练习 3 里先判断「ERROR 数量是不是 0」，不是 0 才去取最后一条。

---

## 8. 复习：命令替换 `$(...)` —— 把命令的输出存进变量

```bash
total=$(wc -l < data/app.log)
echo "总行数: ${total}"
```

`$(命令)` 会执行里面的命令，把它打印的内容「替换」到这里。所以 `total` 的值就是 `30`。

和 `|| true` 组合：

```bash
errors=$(grep -c 'FATAL' data/app.log || true)
echo "${errors}"     # 输出 0，脚本不会退出
```

---

## 9. shellcheck 会报的写法（check.sh 第 1 步会拦）

| 写法 | shellcheck | 改成 |
|---|---|---|
| `grep 'ERROR' 文件 \| wc -l` | **SC2126**（style）：建议用 grep -c | `grep -c 'ERROR' 文件` |
| `echo "$(grep -c 'ERROR' 文件)"` | **SC2005**（style）：多余的 echo | 直接 `grep -c 'ERROR' 文件` |
| `grep -c 'ERROR' $LOG` | **SC2086**：变量没加双引号 | `grep -c 'ERROR' "${LOG}"` |
| `cat 文件 \| grep 'ERROR'` | 新版 shellcheck 默认不报，但这是「多余的 cat」 | `grep 'ERROR' 文件` |

style 级别也算不通过：check.sh 用的是 shellcheck 默认设置，style 一样报。

---

## 常见坑

1. **把 grep 的参数顺序写反**：`grep 文件 '模式'` 会把文件名当成模式、把模式当成文件名，报 `No such file or directory`。永远是 `grep '模式' 文件`。
2. **`tail -n 2` 和 `tail -n +2` 搞混**：一个是「最后 2 行」，一个是「从第 2 行开始」。去表头用 `+2`。
3. **`set -e` 下 grep 没匹配就退出**：grep 没找到 = 退出码 1。可能 0 匹配的地方加 `|| true`；不要写成 `|| echo 0`。
4. **`wc -l 文件` 带文件名**：脚本里要纯数字就写 `wc -l < 文件`。
5. **`grep -v '#'` 误删行尾带注释的配置**：只想删注释行要写 `grep -v '^#'`。

---

## 练习

| 文件 | 类型 | 内容 |
|---|---|---|
| `ex1_view.sh` | 填空（6 个 TODO，每个 1 行） | head / tail / grep -n / grep -c / wc -l / grep -i |
| `ex2_fix.sh` | 改错（4 处 BUG，已标位置和错误类型） | 参数顺序、`tail -n +N`、grep 退出码、`^` 锚点 |
| `ex3_triage.sh` | 小实战（骨架已给，手写约 12–15 行） | 日志摘要 + 按 ERROR 数量给出 OK/WARNING/CRITICAL 和退出码 0/1/2，还要过两份隐藏日志 |

运行单个练习（容器里）：`bash ex1_view.sh`；看退出码：`bash ex3_triage.sh; echo "退出码: $?"`

检查（**Mac 终端**、本课文件夹里）：`bash check.sh`
它会先在 Mac 上跑 `bash -n` + `shellcheck`，再自动起 ubuntu:24.04 容器真实运行比对。需要 Docker Desktop 开着。

做完全部通过后再看 `SOLUTION_做完再看.md`。
