# Day 14/90 · Shell 脚本 第 3/15 课 · 循环与逐行读文件

预计用时：30–45 分钟

---

## 一、为什么要学

运维脚本里大部分活都是「对一批东西重复做同一件事」：对 `dev staging prod` 三个环境各部署一次；对目录里每个 `.log` 文件各压缩一次；读一份服务器清单（`hosts.txt`、CSV），对每一行的主机各做一次健康检查。没有循环，你只能复制粘贴 50 遍；有了循环，一个 `for` 或 `while` 就够了。

而「逐行读文件」的标准写法 `while IFS= read -r line` 是面试高频题。写错了，脚本在测试数据上能跑，一碰到带空格、带缩进、带反斜杠的真实数据就悄悄出错——这种 bug 最难查。

---

## 二、知识点详解

> 前两课学过的东西今天会直接用：`set -euo pipefail`、变量加双引号、`[[ ]]` 条件判断、`if/then/else/fi`、`-gt -lt -eq` 数字比较、`-z` 判断空字符串。

### 1. `for` 循环：遍历一个固定列表

```bash
#!/usr/bin/env bash
set -euo pipefail

for env in dev staging prod; do
  printf 'deploy -> %s\n' "$env"
done
```

输出：

```
deploy -> dev
deploy -> staging
deploy -> prod
```

逐行解释：

- `for env in dev staging prod; do`：`env` 是循环变量的名字（自己起，不带 `$`）；`in` 后面是要遍历的列表，用空格分隔；`; do` 表示「循环体从这里开始」。`do` 也可以单独写在下一行，那就不需要分号。
- `printf 'deploy -> %s\n' "$env"`：循环体。第一次执行时 `$env` 是 `dev`，第二次是 `staging`，第三次是 `prod`。
- `done`：循环体结束。

> 关于 `printf`：`%s` 是「这里放一个字符串」，`%d` 是「这里放一个整数」，`\n` 是换行。`printf` 不会自动换行，所以格式末尾要写 `\n`。**今天开始一律用 `printf` 输出变量内容**，原因见第 9 节。

### 2. `{1..3}`：遍历一个数字范围

```bash
for i in {1..3}; do
  printf 'attempt %d/3\n' "$i"
done
```

输出：

```
attempt 1/3
attempt 2/3
attempt 3/3
```

- `{1..3}` 叫「花括号展开」，Bash 在运行前把它展开成 `1 2 3`，所以它其实等价于 `for i in 1 2 3`。
- `{1..10}` 就是 1 到 10；`{a..e}` 是 a 到 e。
- 一句带过：花括号里**不能放变量**，`{1..$n}` 不会展开。要用变量做上限，用第 4 节的 `while`。

### 3. `for` + 通配符：遍历文件

```bash
for f in data/logs/*.log; do
  printf 'log: %s\n' "$f"
done
```

- `data/logs/*.log` 是通配符（Linux 第 2 课用过），`*` 匹配任意字符。Bash 把它展开成所有匹配的文件路径，按字母顺序排好。
- 所以 `data/logs/readme.txt` 不会出现——它不以 `.log` 结尾。
- `"$f"` 一定加双引号：文件名里有空格时，不加引号会被拆成两个参数。

**不要写** `for f in $(ls data/logs)`：`ls` 的输出是给人看的，遇到带空格的文件名就拆错了，shellcheck 会报 SC2045。直接用通配符，Bash 自己展开，最安全。

一句带过：如果一个 `.log` 都没有，`$f` 的值会是字面上的 `data/logs/*.log` 这串字符。生产脚本里会在循环体第一行加：

```bash
  if [[ ! -e "$f" ]]; then continue; fi   # 文件不存在就跳过（continue 见第 5 节）
```

### 4. `while` 循环 + 计数器

`for` 适合「列表事先知道」；`while` 适合「只要条件成立就一直做」。

```bash
n=3
while [[ "$n" -gt 0 ]]; do
  printf 'T-%d\n' "$n"
  n=$((n - 1))
done
printf 'liftoff\n'
```

输出：

```
T-3
T-2
T-1
liftoff
```

逐行解释：

- `n=3`：计数器初始值。
- `while [[ "$n" -gt 0 ]]; do`：每一轮开始前检查条件，`n` 大于 0 就进入循环体，否则跳到 `done` 后面。
- `n=$((n - 1))`：`$(( ))` 是**算术展开**，在里面做整数运算，结果替换回来。`$((n - 1))` 就是「n 减 1 的结果」，再赋值回 `n`。括号里的变量可以不写 `$`。
- **这一行漏了就是死循环**：`n` 永远是 3，条件永远成立。（今天的检查器会在 5 秒后强制停掉死循环并告诉你。如果你自己手动跑卡住了，按 `Ctrl+C`。）

#### 重点：为什么不准用 `((n++))`

很多教程写 `((n++))` 来加 1。在开了 `set -e` 的脚本里，这是个坑：

```bash
set -e
n=0
((n++))      # 脚本在这里直接退出！
echo "到不了这里"
```

原因：`(( ))` 这个命令的**退出码**取决于表达式的值——值为 0 时退出码是 1（失败），非 0 时退出码是 0（成功）。`n++` 是「先取旧值，再加 1」，旧值是 0，所以这条命令「失败」，`set -e` 立刻结束脚本，而且没有任何报错信息。

规范写法：**`n=$((n + 1))`**，这是一条赋值语句，退出码永远是 0。本课所有练习都要求这样写，检查器会查。

### 5. `break` 和 `continue`

```bash
for i in 1 2 3 4 5; do
  if [[ "$i" -eq 2 ]]; then
    continue        # 跳过这一轮剩下的部分，直接进入下一轮
  fi
  if [[ "$i" -eq 4 ]]; then
    break           # 整个循环结束，跳到 done 后面
  fi
  printf '%d\n' "$i"
done
```

输出：

```
1
3
```

- `continue`：「这一个我不要了，看下一个」。典型用法：跳过空行、注释行。
- `break`：「整个循环到此为止」。典型用法：找到了要找的东西、重试成功了。

### 6. 逐行读文件（今天最重要的一节）

标准写法，请背下来：

```bash
while IFS= read -r line; do
  printf '%s\n' "$line"
done < data/config.yaml
```

逐个零件解释：

- `read line`：从输入读**一行**，存进变量 `line`。读到文件末尾时 `read` 返回失败（退出码非 0），`while` 的条件不成立，循环自然结束。所以 `while read` 会「一行一行读，读完就停」。
- `-r`：让 `read` 把反斜杠 `\` 当普通字符。不加 `-r`，`C:\data\logs` 会被读成 `C:datalogs`。shellcheck 会对没有 `-r` 的 `read` 报 SC2162。
- `IFS=`：`IFS` 是 Bash 用来「切分单词」的分隔符变量，默认是空格、Tab、换行。`read` 会用它把行首行尾的空格去掉。写 `IFS=`（等号后面什么都不写）就是把它设为空，**行首的缩进原样保留**——读 YAML、Python、Makefile 这种靠缩进的文件时必须这样。
  - 注意 `IFS= read` 这种写法：变量赋值紧跟在命令前面，**只对这一条命令生效**，不会影响脚本其他地方。
- `done < data/config.yaml`：`<` 是**输入重定向**：把这个文件的内容喂给整个 `while` 循环当输入，循环里的 `read` 就从这个文件读。（`>`、`>>`、`2>`、`|` 等其他重定向在 Linux 第 4 课详讲，今天只需要会这一个 `<`。）

**为什么不能用 `for line in $(cat file)`？** 看这个对比：

```bash
# 文件内容只有一行：hello world
for line in $(cat demo.txt); do printf '[%s]\n' "$line"; done
# 输出：
# [hello]
# [world]          ← 一行被按空格拆成了两个「行」

while IFS= read -r line; do printf '[%s]\n' "$line"; done < demo.txt
# 输出：
# [hello world]    ← 正确
```

`$(cat file)` 把整个文件变成一大串文字，然后 `for` 按空格、Tab、换行**全部**拆开，所以它是「按单词」遍历，不是「按行」。shellcheck 会报 SC2013。

### 7. `read` 一次切出多个字段：读 CSV

```bash
while IFS=',' read -r name port state; do
  printf 'name=%s port=%s state=%s\n' "$name" "$port" "$state"
done < data/services.csv
```

对于一行 `web,8080,yes`：

- `IFS=','`：这次让 `read` 用逗号来切。
- `read -r name port state`：切出来的第 1 段给 `name`，第 2 段给 `port`，第 3 段给 `state`。
- 如果一行段数**多于**变量数，多出来的部分全部塞进最后一个变量；段数**少于**变量数，多出来的变量是空字符串（不会触发 `set -u` 报错）。

这就是读主机清单、服务清单的最常用写法，比 `cut`、`awk` 都简单（`awk` 在 Shell 第 5 课讲）。

### 8. 跳过空行和注释行：`[[ ]]` 里的模式匹配

```bash
while IFS= read -r line; do
  if [[ -z "$line" || "$line" == "#"* ]]; then
    continue
  fi
  printf '有效行：%s\n' "$line"
done < data/config.yaml
```

- `-z "$line"`：字符串为空（空行）。
- `||`：「或」，两个条件有一个成立就算成立（`&&` 是「且」）。在 `[[ ]]` 里面直接写就行。
- `"$line" == "#"*`：在 `[[ ]]` 里，`==` 右边**没加引号的 `*`** 是通配符，匹配任意字符；**加了引号的 `"#"`** 是普通字符。合起来就是「以 # 开头」。
  - 如果写成 `"#*"`（星号也在引号里），意思就变成「完全等于 `#*` 这两个字符」，匹配不到注释行。
  - 等价写法：`$line == \#*`（用反斜杠让 `#` 变成普通字符）。两种都行，选一种用熟。

### 9. 为什么用 `printf` 不用 `echo`

`echo "$line"` 在内容是 `-n`、`-e` 这种以减号开头的字符串时会被当成选项；在一些系统的 `sh` 里还会解释反斜杠。`printf '%s\n' "$line"` 把内容原样打印，任何情况都可靠。输出**变量**一律用 `printf`；打印固定文字用 `echo` 也行，但统一用 `printf` 最省心。

### 10. 练习文件第一行的 `cd "$(dirname "$0")"`（照抄即可）

- `$0`：当前脚本自己的路径，比如 `day14-shell-loops/ex1_for.sh`。
- `dirname`：取路径的目录部分，得到 `day14-shell-loops`。
- `$( )`：命令替换，把命令的输出放进来。
- 整句意思：「先切换到脚本所在的目录」。这样不管你在哪里运行脚本，相对路径 `data/...` 都能找到文件。

### 11. 今天会碰到的 shellcheck 报告

检查器要求 shellcheck **零警告**（info 级别也算）。今天最可能撞上的：

| 代码 | 意思 | 怎么改 |
|---|---|---|
| SC2162 | `read` 没加 `-r` | 写成 `read -r` |
| SC2013 | 用 `for ... in $(cat file)` 读文件 | 改成 `while IFS= read -r line; do ... done < file` |
| SC2045 | 用 `for f in $(ls ...)` | 改成 `for f in 目录/*.后缀` |
| SC2086 | 变量没加双引号 | `$f` → `"$f"` |
| SC2034 | 变量定义了但没用到 | 多半是 TODO 还没写完，把用到它的代码写上 |

---

## 三、练习（共 3 道）

| 文件 | 类型 | 内容 |
|---|---|---|
| `ex1_for.sh` | 填空，每个 TODO 1–2 行 | `for` 遍历列表、`{1..3}`、通配符，`while` 倒计时 |
| `ex2_fix.sh` | 改错，4 处 BUG 已标出位置和类型 | 带行号打印 YAML，要求保留缩进和反斜杠、跳过空行 |
| `ex3_services.sh` | 骨架，手写约 10–15 行 | 读 CSV，跳过表头/注释/空行，统计启用的服务 |

每道题的要求和期望输出都写在文件开头的注释里。注意：练习 2 和 3 的检查器会**换一份数据**再跑一次，写死输出过不了。

### 怎么运行

```bash
cd day14-shell-loops
bash ex1_for.sh          # 单独跑某一题，看输出
bash check.sh            # 跑全部检查
```

检查器需要 `shellcheck`，没装的话：`brew install shellcheck`。

---

## 四、常见坑

1. **`((n++))` 让脚本无声退出。** 开了 `set -e` 后，`n` 为 0 时 `((n++))` 的退出码是 1，脚本直接结束，没有任何报错，非常难查。计数一律写 `n=$((n + 1))`。
2. **用 `for line in $(cat file)` 读文件。** 它是按「单词」拆，不是按「行」拆，带空格的行会被拆碎。逐行读文件只用 `while IFS= read -r line; do ... done < file`。
3. **`while read line` 少了 `IFS=` 或 `-r`。** 少了 `IFS=`，行首缩进被吃掉；少了 `-r`，反斜杠被吃掉。测试数据没有这些字符时看不出问题，换成真实数据就错。
4. **文件最后一行没有换行符，最后一行被漏掉。** `read` 读到「没有换行结尾的最后一行」时会把内容读进变量，但返回失败，循环就不处理这一行了。Windows 上编辑的文件、某些工具生成的文件常这样。防御写法：`while IFS= read -r line || [[ -n "$line" ]]; do`（今天的练习数据都以换行结尾，不要求写）。
5. **用 `cat file | while read ...` 统计数量，出了循环计数器变回 0。** 管道 `|` 会让 `while` 在一个「子 shell」里运行，里面改的变量出了循环就丢了（管道在 Linux 第 4 课详讲）。所以统一用 `done < file` 的写法。

---

## 五、做完之后

```bash
git add day14-shell-loops
git commit -m "day14 shell loops and reading files"
git push
```
