# Day 20/90 · Shell 脚本 第 4/15 课 · 函数与参数（$1 $@ getopts）

预计用时：30–45 分钟

---

## 一、为什么要学

真实工作里的运维脚本很少是 10 行的一次性命令。一个「巡检 50 个订阅、把不合规资源导出成 CSV」的脚本，会有 `log`、`die`、`check_xxx` 这些反复调用的小函数；同事拿到你的脚本，第一件事是敲 `./script.sh -h` 看怎么用。**没有函数的脚本 = 复制粘贴地狱；没有参数解析的脚本 = 只有作者自己会用。**

面试里「`"$@"` 和 `$*` 有什么区别」「bash 函数怎么返回值」几乎是 Shell 题的必考点。

---

## 二、知识点详解

### 1. 定义和调用函数

```bash
#!/usr/bin/env bash
set -euo pipefail

say_hi() {          # 定义：函数名() { ... }
  echo "hi"
}

say_hi              # 调用：直接写函数名，跟调用命令一模一样，不加括号
```

- 第 4 行：`say_hi() {` 定义一个叫 `say_hi` 的函数。函数名后面的 `()` 永远是空的——**bash 不在括号里写参数**。
- 第 8 行：调用时就写名字，**不要**写 `say_hi()`。

**关键规则：先定义，后调用。** bash 是从上往下一行行执行的，执行到调用那一行时，函数必须已经被读到过：

```bash
say_hi              # ✗ 报错：say_hi: command not found
say_hi() { echo "hi"; }
```

（一行写完的函数，`}` 前面必须有 `;`。）

### 2. 函数的参数：`$1` `$2` `$#` `"$@"`

函数收参数的方式和脚本收参数**完全一样**。在函数内部：

| 写法 | 含义 |
|---|---|
| `$1` `$2` … | 第 1、2 … 个参数 |
| `$#` | 参数个数 |
| `"$@"` | 全部参数，**每个保持独立**（最常用） |
| `"$*"` | 全部参数**拼成一个字符串**，用空格隔开 |

```bash
show() {
  echo "共 $# 个参数，第一个是：$1"
}

show "a b" c        # 输出：共 2 个参数，第一个是：a b
```

- `"a b"` 带引号，所以是 **1 个**参数（内容里有空格）；`c` 是第 2 个。所以 `$#` 是 2。

⚠️ 注意：**函数里的 `$1` 是函数自己的第一个参数，不是脚本的第一个参数。** 想在函数里用脚本的参数，必须调用时传进去：`main "$@"`。

### 3. `"$@"` 为什么必须加双引号（面试必考）

```bash
print_each() {
  local x
  for x in "$@"; do
    echo "[$x]"
  done
}

print_each "hello world" foo
# [hello world]
# [foo]
```

如果写成 `for x in $@`（没引号），`"hello world"` 会被按空格**拆成两个**：`[hello]` `[world]` `[foo]`。文件名里带空格、消息里带空格时，这就是 bug。shellcheck 会报 **SC2068**。

记一句话：**`"$@"` 是原样转发所有参数的唯一正确写法。**

`"$*"` 什么时候用？当你**就是想要一个拼好的字符串**时，比如打印错误消息：`echo "多余参数: $*"`。

### 4. `local`：函数内部的变量

bash 的变量**默认是全局的**，函数里赋值会改掉外面同名的变量：

```bash
count=10

bad() {
  count=0           # 改的是全局的 count！
}

good() {
  local count=0     # 只在 good 里存在，函数结束就消失
}

good; echo "$count"   # 10
bad;  echo "$count"   # 0  ← 被 bad 偷偷改掉了
```

**生产写法：函数里用到的每个变量都写 `local`。** 这是写可维护脚本的第一条纪律。

常见写法：

```bash
greet() {
  local name="$1"      # 把 $1 起个有意义的名字，后面的代码就好读了
  echo "Hello, ${name}!"
}
```

⚠️ 一个 shellcheck 会报的坑（**SC2155**）：

```bash
local result="$(some_command)"     # ✗ SC2155：some_command 失败了，退出码也会被 local 吃掉
```

正确写法是声明和赋值分两行：

```bash
local result
result="$(some_command)"           # ✓ 命令失败时 set -e 能正常生效
```

（`local name="$1"` 这种右边不是命令替换的，一行写没问题。）

### 5. 函数怎么「返回值」：两种完全不同的东西

这是 bash 和其他语言最不一样的地方。

**(a) `return N` —— 只能返回 0–255 的退出码，表示成功/失败**

```bash
is_txt() {
  local file="$1"
  [[ "${file}" == *.txt ]]      # 最后一条命令的退出码 = 函数的退出码
}

if is_txt "a.txt"; then
  echo "是 txt"
fi
```

- `[[ "${file}" == *.txt ]]`：`==` 右边**不加引号**时 `*` 是通配符，意思是「以 .txt 结尾」。加了引号 `"*.txt"` 就变成字面量匹配，只认文件名恰好叫 `*.txt` 的。
- 函数没写 `return` 时，**最后一条命令的退出码就是函数的退出码**。所以上面不用写 `if ... then return 0 else return 1`，一行就够。
- 这种「回答是/否」的函数，函数里**不要 echo**，只靠退出码。

**(b) `echo` + `$( )` —— 返回字符串数据**

```bash
make_url() {
  echo "https://$1/health"
}

url="$(make_url "example.com")"     # $( ) 把函数的 stdout 捕获成字符串
echo "${url}"                       # https://example.com/health
```

- `$( ... )` 叫**命令替换**：执行括号里的东西，把它打印到 stdout 的内容拿回来。
- 常见错误：`url=make_url "example.com"` —— 这根本没调用函数，而是「带着环境变量 url=make_url 去执行一个叫 example.com 的命令」，结果是 `command not found`。

**一句话：`return` 回答「成功没有」，`echo` 交出「数据」。** 不要用 `return` 返回数据。

### 6. 错误消息打到 stderr：`>&2` 和 `die` 模式

```bash
die() {
  echo "错误: $1" >&2     # >&2 把这行输出送到 stderr（标准错误）
  exit 1                  # 在函数里 exit = 结束整个脚本
}

[[ -f config.yaml ]] || die "找不到 config.yaml"
```

- `>&2`：Linux 第 4 课学过的重定向，「把 stdout 改道到 stderr」。错误信息必须走 stderr，这样别人 `./script.sh > result.txt` 时错误不会混进结果文件，还能在终端上看到。
- 在函数里，`return` 只退出函数，**`exit` 退出整个脚本**。`die` 就是要用 `exit`。
- `A || B`：A 失败才执行 B。`[[ -f config.yaml ]] || die ...` 读作「文件存在，否则就死」。

### 7. `main "$@"` 模式（生产脚本的标准结构）

```bash
#!/usr/bin/env bash
set -euo pipefail

log() { ... }
die() { ... }

main() {
  # 所有主逻辑在这里，用 $1 "$@" 拿脚本参数
  ...
}

main "$@"       # 文件最后一行：把脚本收到的全部参数原样转交给 main
```

好处：① 函数全部定义完才开始执行，不会有「先调用后定义」的问题；② main 里的变量也能用 `local`；③ 结构一眼就懂。**今后写的脚本都用这个结构。**

如果你写了 `main` 却在最后只写 `main`（没传 `"$@"`），而 main 里又用了 `$1`，shellcheck 会报 **SC2120/SC2119**——它在提醒你「你忘了把参数传进去」。

### 8. `case` 语句（getopts 要用到）

`case` 是「一个值跟多个模式比」的写法，比一串 `if/elif` 干净：

```bash
level="WARN"

case "${level}" in
  INFO | WARN)            # 匹配 INFO 或 WARN（| 表示「或」）
    echo "普通"
    ;;                    # ;; 表示这个分支结束
  ERROR)
    echo "严重"
    ;;
  *)                      # * 匹配任何值 = 「其他情况」，放最后
    echo "不认识的级别: ${level}"
    ;;
esac                      # case 倒过来写，表示结束
```

- 一个分支什么都不做，可以写成 `INFO | WARN) ;;`。
- 模式里可以用通配符：`*.log)` 匹配以 .log 结尾的值。

### 9. `getopts`：解析 `-h -l VALUE` 这样的选项

```bash
main() {
  local verbose="no"
  local name="world"
  local opt

  while getopts "vn:" opt; do
    case "${opt}" in
      v) verbose="yes" ;;
      n) name="${OPTARG}" ;;
      *) echo "用法: $0 [-v] [-n NAME]" >&2; exit 2 ;;
    esac
  done
  shift $((OPTIND - 1))

  echo "verbose=${verbose} name=${name} 剩余参数个数=$#"
}

main "$@"
```

运行 `bash demo.sh -v -n Bob x y` → `verbose=yes name=Bob 剩余参数个数=2`

逐行解释：

- `getopts "vn:" opt`：**选项字符串** `"vn:"` 声明认识哪些选项。字母后面带 `:` 表示「这个选项要带一个值」。所以 `-v` 是开关，`-n` 后面要跟值。
- `while getopts ...; do ... done`：每循环一次处理一个选项，把选项字母放进变量 `opt`；处理完所有选项后 getopts 返回失败，循环结束。
- `OPTARG`：如果当前选项带值（如 `-n Bob`），值就在 `$OPTARG` 里。
- `*)`：遇到不认识的选项（`-x`）或者该带值却没带（只写了 `-n`），getopts 会自己往 stderr 打一句英文提示，并把 `opt` 设成 `?`——它会落进 `*)` 分支。这里打用法、退出。
- **退出码 2** 是命令行工具的惯例：「用法错误」。1 一般表示「运行时出错」。
- `shift $((OPTIND - 1))`：
  - `OPTIND` 是 getopts 维护的「下一个要处理的参数的位置」。上例处理完 `-v -n Bob` 后，`OPTIND` 是 4。
  - `$(( ))` 是算术，`$((4 - 1))` 就是 3。
  - `shift 3` 把前 3 个参数（`-v` `-n` `Bob`）丢掉，`$@` 只剩 `x y`。所以之后 `$#` 就是「选项之外还剩几个参数」。
- getopts 的限制（知道即可）：只支持单字母短选项（`-n`），不支持 `--name` 长选项。工作中 90% 的内部脚本短选项完全够用。

### 10. `${1:-默认值}`（顺带一提）

在 `set -u` 下，访问不存在的 `$1` 会直接报错 `unbound variable`。想要「没传就用默认值」：

```bash
env="${1:-dev}"      # 有 $1 就用 $1，没有就用 dev
```

---

## 三、常见坑

1. **先调用后定义** → `command not found`。用 `main "$@"` 放在文件最后，彻底杜绝。
2. **`$@` 不加引号** → 带空格的参数被拆开。永远写 `"$@"`（shellcheck SC2068）。
3. **函数里忘了 `local`** → 悄悄改掉外面同名变量，这种 bug 最难查。
4. **`x=func arg` 想拿函数输出** → 应该是 `x="$(func arg)"`。还有：`local x="$(func)"` 会被 shellcheck SC2155 报，要拆成两行。
5. **用 `return` 返回字符串或大数字** → `return` 只能 0–255，只表示成功/失败。数据用 `echo` 交出、`$( )` 接住。另外：错误信息别忘了 `>&2`，不然会被当成「数据」混进 `$( )` 的结果里。

---

## 四、今天的练习（3 道）

| 文件 | 类型 | 内容 |
|---|---|---|
| `ex1_functions.sh` | 填空（4 个 TODO） | `local`、`$#`、用退出码当返回值、`die` |
| `ex2_fix_me.sh` | 改错（4 处 BUG，已标位置和类型） | 调用顺序、`"$@"`、`local`、命令替换 |
| `ex3_log.sh` | 小实战（骨架 + TODO） | 用 getopts 写一个能 `-h -l -m` 的日志工具 |

做法：在 Zed 里打开题目文件，读顶部注释，填 TODO。随时运行：

```bash
bash check.sh
```

每题会打印 ✓/✗，失败会告诉你是哪条需求、往哪个方向改。shellcheck 必须零警告。

---

做完后：

```bash
git add .
git commit -m "day20 shell functions and getopts"
git push
```
