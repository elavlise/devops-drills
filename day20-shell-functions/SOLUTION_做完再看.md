# Day 20 参考答案（做完再看）

> 先自己做到 `bash check.sh` 3/3，再来对照。

---

## 练习 1：ex1_functions.sh

```bash
greet() {
  local name="$1"
  echo "Hello, ${name}!"
}

count_args() {
  echo "收到 $# 个参数"
}

is_log_file() {
  local file="$1"
  [[ "${file}" == *.log ]]
}

die() {
  echo "错误: $1" >&2
  exit 1
}
```

为什么这样写：

- **TODO 1**：`local name="$1"`。用 `local` 是为了不污染全局；把 `$1` 改名成 `name`，后面的代码一看就懂。
- **TODO 2**：`$#` 是参数个数。注意 `count_args "a" "b c" "d"` 是 3 个，因为 `"b c"` 带引号算一个。
- **TODO 3**：`[[ ]]` 自己就有退出码，它是函数最后一条命令，所以它的退出码就是函数的退出码。
  - 啰嗦但能过的写法：`if [[ ... ]]; then return 0; else return 1; fi`——能过检查，只是多余，生产代码里会被 review 说「直接写条件」。
  - **错误写法**：`[[ "${file}" == "*.log" ]]`（给 `*.log` 加了引号）→ 变成字面量比较，永远是假，check.sh 判失败。
  - **错误写法**：保留了下面的 `return 1` → 函数永远返回失败，check.sh 判失败。
- **TODO 4**：`>&2` 送到 stderr，`exit 1` 结束整个脚本。
  - 捷径写法：用 `return 1` 代替 `exit 1`。它**能通过 check.sh**——因为本题里 `die` 是在 `then` 分支里调用的（不在条件里），`set -e` 看到它返回 1 就把整个脚本终止了，退出码碰巧也是 1。**但这是靠 set -e 的副作用碰运气**：一旦有人写 `die "x" || true` 或者在 `if` 条件里调用，脚本就会继续往下跑。`die` 的语义就是「结束脚本」，必须写 `exit`。

---

## 练习 2：ex2_fix_me.sh

```bash
set -euo pipefail

total=10

print_args() {
  local i=1
  local arg
  for arg in "$@"; do               # BUG 2：加双引号
    echo "第 ${i} 个参数: ${arg}"
    i=$((i + 1))
  done
}

make_greeting() {
  echo "Hi, $1"
}

show_temp() {
  local total=0                     # BUG 3：加 local
  echo "临时计数从 ${total} 开始"
}

print_args "$@"                     # BUG 1：挪到所有定义之后

show_temp

msg="$(make_greeting "Bob")"        # BUG 4：命令替换
echo "${msg}"

echo "total = ${total}"
```

- **BUG 1**：bash 从上往下执行，调用时函数必须已定义。shellcheck 报 SC2218。根治办法是 `main "$@"` 结构。
- **BUG 2**：`$@` 不加引号，`"hello world"` 被拆成 `hello` 和 `world`，输出变成 3 行。shellcheck 报 SC2068（error 级）。
- **BUG 3**：没有 `local` 时，`show_temp` 把全局 `total` 改成 0，最后一行变成 `total = 0`。shellcheck **不会**报这个——这类 bug 只能靠纪律：函数里的变量一律 `local`。
- **BUG 4**：`msg=make_greeting "Bob"` 实际上是「以环境变量 msg=make_greeting 执行命令 Bob」，报 `Bob: command not found`，在 `set -e` 下脚本直接退出（退出码 127）。
  - 有人会写 `msg=$(make_greeting "Bob")`（外面不加双引号）。赋值语句右边的 `$( )` 不会被拆词，所以这里能过 shellcheck 也能跑对；但统一加双引号是更好的习惯，不用记「哪里可以不加」。

---

## 练习 3：ex3_log.sh

```bash
log() {
  local level="$1"
  local message="$2"
  if [[ "${level}" == "ERROR" ]]; then
    echo "[${level}] ${message}" >&2
  else
    echo "[${level}] ${message}"
  fi
}

main() {
  local level="INFO"
  local message=""
  local opt

  while getopts "hl:m:" opt; do
    case "${opt}" in
      h)
        usage
        exit 0
        ;;
      l)
        level="${OPTARG}"
        ;;
      m)
        message="${OPTARG}"
        ;;
      *)
        usage >&2
        exit 2
        ;;
    esac
  done

  shift $((OPTIND - 1))

  if [[ $# -gt 0 ]]; then
    echo "错误: 多余参数: $*" >&2
    exit 2
  fi

  if [[ -z "${message}" ]]; then
    echo "错误: 必须提供 -m MESSAGE" >&2
    exit 2
  fi

  case "${level}" in
    INFO | WARN | ERROR) ;;
    *)
      echo "错误: 无效的级别: ${level}" >&2
      exit 2
      ;;
  esac

  log "${level}" "${message}"
}

main "$@"
```

为什么这样写：

- **先校验、后干活**（TODO E/F/G 都在 `log` 之前）：输入不合法就立刻失败退出，不做任何事。这叫 **fail fast**，生产脚本的基本原则——尤其是会改东西的脚本，参数错了却跑了一半，后果比直接报错严重得多。
- **`usage >&2`**：`-h` 是用户主动要帮助，用法打到 stdout、退出码 0；用错了选项，用法是「错误信息」，打到 stderr、退出码 2。这是 Unix 工具的通行约定（试试 `ls --help` 和 `ls --zzz` 的区别）。
- **`"$*"` vs `"$@"`**：错误消息要的是「拼成一句话」，所以用 `"$*"`。这是 `"$*"` 少有的正确用途。
- **`case` 做白名单校验**：比 `[[ "${level}" == INFO || "${level}" == WARN || ... ]]` 干净，加新级别只改一处。
- **双引号**：`"${message}"` 全程带引号，`"a  b"` 的两个空格才能保留。如果 log 里写成 `echo [${level}] ${message}`（不带引号），shellcheck 直接报 SC2086，check.sh 判失败；就算关掉 shellcheck，两个空格也会被压成一个，需求 1 判失败。

可以更进一步但今天不要求的（之后的课会讲）：
- 日志加时间戳：`echo "$(date '+%F %T') [${level}] ${message}"`。
- getopts 选项字符串以 `:` 开头（`":hl:m:"`）可以关掉 getopts 自己的英文报错，改成自己打印中文消息——属于锦上添花，工作中两种写法都常见。

---

## 面试题

### Q1：`$@`、`"$@"`、`$*`、`"$*"` 有什么区别？

答：
- `"$@"`：把每个参数作为**独立的一项**原样展开，参数里的空格保留。用于把参数转发给其他命令/函数（`main "$@"`、`for x in "$@"`），**99% 的场景用它**。
- `"$*"`：把所有参数用空格（准确说是 `IFS` 的第一个字符）**拼成一个字符串**。用于打印日志、拼消息。
- `$@` 和 `$*` 不加引号时行为一样：全部展开后再按空格拆词、再做通配符展开，带空格的参数会被拆坏。几乎没有正当用途，shellcheck 会报。

举例：`./s.sh "a b" c`，`for x in "$@"` 循环 2 次；`for x in $@` 循环 3 次；`for x in "$*"` 循环 1 次（`a b c`）。

### Q2：bash 函数怎么返回值？`return` 和 `exit` 有什么区别？

答：
- bash 函数有两条「返回」通道：
  1. **退出码**：`return N`（0–255），0 表示成功。没写 `return` 时，函数的退出码就是最后一条命令的退出码。用于 `if func; then` 这种判断。
  2. **stdout**：函数里 `echo` 数据，调用方用 `result="$(func)"` 捕获。用于返回字符串、数字等数据。所以函数里的日志/错误信息要打到 stderr（`>&2`），否则会混进捕获结果。
- `return` 只结束**当前函数**，回到调用处继续执行；`exit` 结束**整个脚本**（在 `$( )` 子 shell 里调用时只结束那个子 shell）。
- 加分点：函数变量默认全局，要用 `local` 限定作用域；`local x="$(cmd)"` 会吞掉 cmd 的退出码（SC2155），应分两行写。
