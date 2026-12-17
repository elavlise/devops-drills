# Day 14 参考答案（做完再看）

先自己跑到 `bash check.sh` 全过，再来对照。

---

## 练习 1：ex1_for.sh

```bash
# TODO 1
for env in dev staging prod; do
  printf 'deploy -> %s\n' "$env"
done

# TODO 2
for i in {1..3}; do
  printf 'attempt %d/3\n' "$i"
done

# TODO 3
for f in data/logs/*.log; do
  printf 'log: %s\n' "$f"
done

# TODO 4a / 4b
n=3
while [[ "$n" -gt 0 ]]; do
  printf 'T-%d\n' "$n"
  n=$((n - 1))
done
printf 'liftoff\n'
```

为什么这样写：

- TODO 1：列表直接写在 `in` 后面，用空格分隔，不加引号（加了引号 `"dev staging prod"` 就变成一个元素，只循环一次）。
- TODO 2：`{1..3}` 由 Bash 展开成 `1 2 3`。等价写法 `for i in 1 2 3` 输出也对，但检查器要求今天练 `{1..3}`，会判失败。
- TODO 3：通配符直接放在 `in` 后面，**不加引号**（加了引号 `"data/logs/*.log"` 就不展开了，`f` 只会是那串字面字符）。循环体里用 `"$f"` 时才加引号。
- TODO 4：`[[ "$n" -gt 0 ]]` 是数字比较；`n=$((n - 1))` 是规范的自减。

捷径与代价：

- `((n--))`：在本题里 `n` 从 3 减到 1，`((n--))` 取到的旧值都不是 0，**碰巧不会**触发 `set -e` 退出，脚本能跑出正确结果。但检查器按要求**判失败**。理由：同样的写法换成 `((n++))` 从 0 开始就会让脚本无声退出，养成习惯迟早踩到。
- `for f in $(ls data/logs/*.log)`：在本题数据上能跑出正确结果，但 shellcheck 报 SC2045（error 级），检查器**判失败**。代价：文件名带空格就拆错。
- `while [ $n -gt 0 ]`（单括号、变量不加引号）：本题能跑对，而且 shellcheck 能看出 `n` 一定是数字，**不会报**，检查器判通过。但这是靠 shellcheck 猜对了：一旦 `n` 来自用户输入或文件内容，它就会报 SC2086。统一写 `[[ "$n" -gt 0 ]]`，不用去记哪种情况会被放过。

---

## 练习 2：ex2_fix.sh

```bash
while IFS= read -r line; do          # BUG 1
  n=$((n + 1))                       # BUG 2
  if [[ -z "$line" ]]; then
    continue                         # BUG 3
  fi
  printf '%d| %s\n' "$n" "$line"
  printed=$((printed + 1))
done < "$file"                       # BUG 4
```

逐处解释：

- **BUG 1**：`read line` → `IFS= read -r line`。`IFS=` 保住行首缩进，`-r` 保住反斜杠。两个缺一个都不行：
  - 只加 `-r`（`while read -r line`）：shellcheck 不报，**但输出缩进丢失，检查器判失败**（diff 里能看到 `2| name: web` 少了两个空格）。
  - 只加 `IFS=`（`while IFS= read line`）：shellcheck 报 SC2162，检查器判失败；而且 `C:\data\logs` 会变成 `C:datalogs`。
- **BUG 2**：`((n++))` → `n=$((n + 1))`。第一轮 `n` 为 0，`((n++))` 退出码为 1，`set -e` 让脚本无声退出，什么都不打印。
- **BUG 3**：`break` → `continue`。`break` 遇到第 4 行的空行就结束整个循环，第 5、6 行永远读不到。
- **BUG 4**：`done "$file"` → `done < "$file"`。没有 `<`，Bash 把 `"$file"` 当成 `done` 后面多出来的词，直接语法错误。`"$file"` 加引号是防止路径带空格。

注意行号的顺序：`n=$((n + 1))` 必须在 `continue` **之前**，这样空行也被计数，下一行的行号才是 5。如果把加 1 挪到 `continue` 后面，行号会变成 1 2 3 4 5，检查器判失败。

---

## 练习 3：ex3_services.sh

```bash
input="data/services.csv"
total=0
enabled=0

while IFS=',' read -r name port state; do
  if [[ -z "$name" || "$name" == "name" || "$name" == "#"* ]]; then
    continue
  fi
  total=$((total + 1))
  if [[ "$state" == "yes" ]]; then
    printf '[ON ] %s:%s\n' "$name" "$port"
    enabled=$((enabled + 1))
  else
    printf '[OFF] %s\n' "$name"
  fi
done < "$input"

printf 'enabled: %d/%d\n' "$enabled" "$total"
```

为什么这样写：

- `IFS=',' read -r name port state`：一次切出三个字段，不需要 `cut`、`awk`，也不开额外进程。`IFS=','` 只对这一次 `read` 生效。
- 跳过条件判断的是 `name`（第一个字段），因为：
  - 空行：三个字段全是空，`name` 为空；
  - 表头：`name` 等于字面的 `name`；
  - 注释行 `# legacy,1234,yes`：`name` 是 `# legacy`，以 `#` 开头。如果不跳过，它会被当成一个启用的服务，`enabled` 变成 3/5——这正是真实事故的样子：注释掉的旧服务被脚本「复活」。
- 三个条件放在**同一个** `[[ ]]` 里用 `||` 连接，读起来就是一句话：「空的、或者是表头、或者是注释，就跳过」。
- `total=$((total + 1))` 放在 `continue` **之后**，所以被跳过的行不计入总数。
- `"$state" == "yes"`：只有严格等于 `yes` 才算启用，`no`、`YES`、空值都算未启用——「白名单」思路，默认不启用，比「不等于 no 就算启用」更安全。

捷径与代价：

- `if [[ -z "$name" ]]; then continue; fi` 分成三个 `if` 写：完全正确，检查器判通过，只是更长。
- 用 `[[ $name == \#* ]]` 代替 `"$name" == "#"*`：完全等价，检查器判通过。
- 用 `echo "[ON ] $name:$port"` 代替 `printf`：在本题数据上 Bash 里能跑对，检查器判通过；但按 README 第 9 节，输出变量内容统一用 `printf` 更可靠。
- 用 `cat "$input" | while IFS=',' read -r ...`：循环跑在子 shell 里，结束后 `total` 和 `enabled` 还是 0，输出 `enabled: 0/0`；shellcheck 也会报 SC2030/SC2031（info，「变量在子 shell 里被修改，出来就丢了」），检查器判失败。

---

## 面试题

### 面试题 1：在 Bash 里怎么逐行读一个文件？为什么不能用 `for line in $(cat file)`？

**参考回答：**

标准写法是：

```bash
while IFS= read -r line; do
  printf '%s\n' "$line"
done < file
```

- `read` 每次读一行，读到文件末尾返回非 0，循环结束。
- `IFS=` 防止行首行尾空白被去掉；`-r` 防止反斜杠被当成转义符。
- `< file` 把文件作为整个循环的输入，循环在当前 shell 里运行，循环里修改的变量在循环结束后还能用。

`for line in $(cat file)` 的问题是：`$(cat file)` 的结果会按 IFS（空格、Tab、换行）做单词拆分，所以它是按「单词」而不是按「行」遍历，带空格的行会被拆成多段；另外结果还会做通配符展开，行里有 `*` 时可能被替换成当前目录的文件名。

加分点：提到文件最后一行没有换行符时会漏读，防御写法是 `while IFS= read -r line || [[ -n "$line" ]]`。

### 面试题 2：下面这段脚本为什么最后打印的是 0？怎么改？

```bash
count=0
cat hosts.txt | while IFS= read -r host; do
  count=$((count + 1))
done
echo "$count"
```

**参考回答：**

管道 `|` 两边的命令各自在一个**子 shell**（子进程）里运行。`while` 循环在子 shell 里把 `count` 加到了正确的值，但子 shell 结束后，它里面的变量就随之消失，父 shell 里的 `count` 从来没被改过，还是 0。

改法：去掉管道，用输入重定向，让 `while` 在当前 shell 里运行：

```bash
count=0
while IFS= read -r host; do
  count=$((count + 1))
done < hosts.txt
echo "$count"
```

这样还顺便省掉了一个多余的 `cat` 进程。shellcheck 对原写法会报 SC2030/SC2031，提醒的正是这个子 shell 问题。
