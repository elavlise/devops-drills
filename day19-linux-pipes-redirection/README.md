# Day 19/90 · Linux 第 4/15 课 · 管道与重定向

预计用时：30–45 分钟

---

## 为什么要学

凌晨告警：网站 5xx 飙升。你 SSH 上服务器，没有 Grafana、没有 Kibana，只有一个几百 MB 的 `access.log`。这时候能不能在 30 秒内用一条管道回答「哪个 IP 打得最多、哪个接口在报 500」，就是会不会 Linux 的分界线。面试里「统计访问日志 Top N IP」几乎是必考题。

另外你每天写的脚本、CI 里的每一步，都在用重定向：日志写进文件、错误丢到 stderr、`2>/dev/null` 屏蔽噪音。你上周在 CI 课里写过 `>&2`，今天把这一整套彻底讲透。

---

## 怎么练

和以前一样，在容器里练，不碰 Mac 本机：

```bash
cd ~/Dev/devops-drills/day19-linux-pipes-redirection
docker run -it --rm -v "$PWD":/work -w /work ubuntu:24.04 bash
```

下面所有例子都可以直接在容器里敲。`data/` 目录里有今天用的日志。

---

## 一、三个标准流

每个程序启动时都自带 3 个「通道」，每个有一个编号：

| 编号 | 名字 | 默认连到哪里 | 用途 |
|---|---|---|---|
| 0 | stdin（标准输入） | 键盘 | 程序读数据的地方 |
| 1 | stdout（标准输出） | 屏幕 | 正常结果 |
| 2 | stderr（标准错误） | 屏幕 | 错误、警告 |

stdout 和 stderr **默认都显示在屏幕上**，所以你平时分不出来。但它们是两条独立的通道，可以分别送到不同地方——这就是「重定向」。

`data/noisy.sh` 是今天准备的「吵闹程序」，它往两个通道都写东西：

```bash
bash data/noisy.sh
```

屏幕上 3 行全出来了。接下来学怎么把它们拆开。

---

## 二、`>` 覆盖写，`>>` 追加写

```bash
echo "第一行" > notes.txt     # > ：把 stdout 写进文件。文件不存在就创建；存在就【清空后再写】
echo "第二行" > notes.txt     # 又清空了！现在文件里只有「第二行」
echo "第三行" >> notes.txt    # >> ：追加到文件末尾，不清空
cat notes.txt                 # 输出：第二行、第三行
```

- `>` 就是「覆盖」。对重要文件手滑一个 `>`，内容直接没了，没有回收站。
- `>>` 是「追加」。写日志、往报告里一段段加内容，用它。

**练习 1 的 TODO 1、2 就是这个**：先用 `>` 写 ERROR 行（保证文件是新的），再用 `>>` 把 WARN 行接在后面。

---

## 三、`2>`、`/dev/null`、`2>&1`

**只重定向 stderr：在 `>` 前面写上编号 2**

```bash
bash data/noisy.sh 2> err.txt
```

- 屏幕上只剩 2 行 stdout；
- stderr 那 1 行进了 `err.txt`。

`>` 其实是 `1>` 的简写，编号 1 可以省略。所以：

```bash
bash data/noisy.sh > out.txt 2> err.txt   # stdout 进 out.txt，stderr 进 err.txt，屏幕上什么都没有
```

**`/dev/null`：黑洞**

`/dev/null` 是一个特殊文件，写进去的东西直接消失。想丢掉某个通道就把它重定向到这里：

```bash
bash data/noisy.sh 2>/dev/null    # 丢掉 stderr，屏幕上只剩 stdout
bash data/noisy.sh > /dev/null    # 丢掉 stdout，屏幕上只剩 stderr
```

常见用法：`grep -r xxx / 2>/dev/null`，把一堆「Permission denied」噪音丢掉，只看结果。

**`2>&1`：把 stderr 送到「stdout 现在去的地方」**

想把两个通道都写进**同一个**文件：

```bash
bash data/noisy.sh > all.txt 2>&1
```

读法：`2>&1` = 「2 号通道，去 1 号通道现在去的地方」。`&1` 的 `&` 表示「这是通道编号，不是叫 1 的文件」。

**顺序很重要（面试高频）：重定向从左往右依次生效。**

```bash
bash data/noisy.sh > all.txt 2>&1   # ✓ 先把 1 指向 all.txt；再让 2 跟着 1 → 都进文件
bash data/noisy.sh 2>&1 > all.txt   # ✗ 先让 2 跟着 1（此时 1 还是屏幕）→ 2 去了屏幕；再把 1 改到文件
```

第二种写法 stderr 还是显示在屏幕上，shellcheck 会报 `SC2069`。

（bash 还有个简写 `&> all.txt`，效果等于 `> all.txt 2>&1`。能看懂就行，脚本里写完整形式更通用。）

---

## 四、`<`：让命令从文件读 stdin

```bash
wc -l data/app.log      # 输出：10 data/app.log   ← 带文件名
wc -l < data/app.log    # 输出：10                ← 只有数字
```

区别在于：

- 第一种是你把文件名**作为参数**交给 `wc`，它知道文件名，所以打印出来；
- 第二种是 shell 打开文件，把内容**从 stdin 灌进去**，`wc` 根本不知道文件叫什么，只能输出数字。

**脚本里要拿「纯数字」时，就用 `wc -l < 文件`。**

---

## 五、管道 `|`：把左边的 stdout 接到右边的 stdin

```bash
grep ERROR data/app.log | wc -l
```

- `grep` 的 stdout 不上屏，而是直接成为 `wc` 的 stdin；
- `wc -l` 数出有几行。

可以一直接下去，每一节只做一件小事——这就是 Linux 的哲学：

```bash
grep ERROR data/app.log | sort | head -n 2
```

**关键：管道只传 stdout，不传 stderr。**

```bash
bash data/noisy.sh | grep 第
```

stderr 那行照样直接出现在屏幕上，`grep` 根本没收到它。要让 stderr 也进管道：`命令 2>&1 | grep ...`。

**`>` 和 `|` 别搞混：**

- `>` 后面跟的是**文件名**；
- `|` 后面跟的是**命令**。

`grep ERROR data/app.log > sort` 不会排序，而是创建了一个叫 `sort` 的文件（练习 2 的 BUG 2）。shellcheck 会报 `SC2238`。

---

## 六、管道里的常用工具

今天的练习 3 要用这几个。Shell 第 5 课还会深入讲，今天只学最常用的用法。

**`cut -d' ' -f N`：按分隔符切开，取第 N 列**

```bash
cut -d' ' -f1 data/access.log | head -n 3
```

- `-d' '`：用空格当分隔符（d = delimiter）；
- `-f1`：取第 1 个字段（f = field）。这里就是 IP。

访问日志每行长这样，按空格数：

```
10.0.0.5 - - [24/Dec/2026:08:00:00 +0800] "GET /index.html HTTP/1.1" 200 512
   1     2 3          4             5       6       7           8      9   10
```

第 1 列是 IP，第 7 列是路径，第 9 列是状态码。

**`sort`：排序**

```bash
cut -d' ' -f1 data/access.log | sort
```

- `sort` 默认按文字排序；
- `sort -n` 按数字大小排；
- `sort -rn` 按数字从大到小（r = reverse）；
- `sort -u` 排序并去掉重复行（u = unique）。

**`uniq -c`：把相邻的重复行合并，并在前面加上出现次数**

```bash
cut -d' ' -f1 data/access.log | sort | uniq -c
```

输出类似 `      3 10.0.0.1`（前面的空格是 uniq 自动补的，用来对齐）。

⚠️ `uniq` **只合并相邻的**重复行，所以前面一定要先 `sort`。面试官很爱问这个：「为什么 uniq 前面要 sort？」

**`grep -c`：数有几行匹配**

```bash
grep -c ERROR data/app.log     # 输出：3
cut -d' ' -f9 data/access.log | grep -c '^4'   # 状态码以 4 开头的有几行
```

`'^4'` 的 `^` 表示「行首」，`^4` 就是「以 4 开头」。

**拼起来：经典的「Top N」管道**

```bash
cut -d' ' -f1 data/access.log | sort | uniq -c | sort -rn | head -n 3
```

逐节解释：

1. 取出所有 IP；
2. 排序，让相同的 IP 挨在一起；
3. 合并并计数；
4. 按次数从大到小排；
5. 取前 3 个。

这一条背下来，面试和值班都用得上。

---

## 七、`tee`：一边上屏，一边写文件

管道是一条直线，`tee` 像水管上的 T 形接头：数据继续往下流（上屏），同时复制一份写进文件。

```bash
grep ERROR data/app.log | tee errors.txt       # 屏幕上看得到，errors.txt 里也有
echo "第二批" | tee -a errors.txt              # -a：追加（不加 -a 会覆盖）
```

**`tee` 不加 `-a` 也是覆盖**，和 `>` 一样会清空文件（练习 2 的 BUG 4）。

面试加分点：`sudo echo "x" > /etc/某文件` 会报 Permission denied。原因是 `>` 是**当前 shell**（普通用户）在打开文件，`sudo` 只提升了 `echo` 的权限。正确写法：

```bash
echo "x" | sudo tee /etc/某文件 > /dev/null
```

`tee` 是被 sudo 提权后运行的程序，由它来写文件；最后的 `> /dev/null` 只是不让内容在屏幕上再显示一遍。

---

## 八、`$( )`：把命令的输出存进变量

```bash
count=$(grep -c ERROR data/app.log)
echo "ERROR 有 $count 行"
```

- `$( )` 里面的命令会先运行；
- 它的 stdout 被「抓」出来，替换到这个位置，这里就赋给了变量 `count`。

管道也可以放进去：

```bash
total=$(wc -l < data/app.log)
```

注意 `=` 两边**不能有空格**（Shell 第 1 课学过）。

---

## 九、`{ }`：把好几条命令的输出当成一个整体

想把好几条命令的输出一起写进同一个文件，不用每行都写 `>> 文件`：

```bash
{
  echo "== 报告 =="
  grep -c ERROR data/app.log
  echo "== 结束 =="
} > report.txt
```

`{ }` 里所有命令的 stdout 合成一股，一次性重定向。同样可以接管道：

```bash
{
  echo "== 报告 =="
  grep -c ERROR data/app.log
} | tee report.txt       # 整块输出同时上屏、写文件
```

写法要点：

- `{` 后面要换行（或者跟一个空格）；
- 写成一行时，`}` 前面必须有 `;`，比如 `{ echo a; echo b; } > f`。

多行写法最不容易出错。

---

## 十、坑和检查器会报的写法

**1. `set -o pipefail` 下 `grep` 找不到会让脚本退出**

`grep` 没找到匹配时退出码是 1。在 `set -euo pipefail` 的脚本里，这会被当成失败，脚本直接退出。本课的数据都保证能找到匹配，你不用处理；真实脚本里遇到「找不到也正常」的情况，Shell 第 6 课讲怎么处理。

**2. shellcheck 会报的几条（本课要求零警告）：**

| 写法 | 代码 | 改成 |
|---|---|---|
| `cmd 2>&1 > file` | SC2069 | `cmd > file 2>&1` |
| `grep x f > sort` | SC2238 | `grep x f \| sort` |
| `grep x f \| wc -l` | SC2126（style） | `grep -c x f` |
| 连续好几行 `>> 同一个文件` | SC2129（style） | 用 `{ ...; } >> file` 一次写 |
| `cat f \| grep x` | SC2002（部分版本会报） | `grep x f`（「无用的 cat」） |

最后一条也是代码评审里常被指出的：`grep` 自己就能读文件，不需要 `cat` 喂给它。

---

## 常见坑

1. **对重要文件用了 `>`**：内容瞬间清空。追加用 `>>`；不确定时先 `cp` 备份。
2. **`2>&1` 写在了 `> 文件` 前面**：stderr 还是跑到屏幕上。记住「先定 1 去哪，再让 2 跟着 1」。
3. **`uniq -c` 前面忘了 `sort`**：同一个 IP 被拆成好几段分别计数，Top N 全错，而且不报错。
4. **以为管道能传 stderr**：报错照样出现在屏幕上，下游命令根本没收到。要传就用 `2>&1 |`。
5. **想要纯数字却写了 `wc -l 文件`**：结果带着文件名，拿去做比较或计算就出错。要用 `wc -l < 文件`。

---

## 今天的练习（3 道）

| 文件 | 类型 | 内容 |
|---|---|---|
| `ex1-redirect.sh` | 填空（5 个 TODO） | `>`、`>>`、`wc -l <`、`2>`、`2>/dev/null` |
| `ex2-fix.sh` | 改错（4 处 BUG，标了类型） | 覆盖 vs 追加、管道 vs 重定向、`2>&1` 顺序、`tee -a` |
| `ex3-report.sh` | 小实战（骨架） | 用管道算访问日志报告：总数、5xx、Top 3 IP、404 路径，`tee` 同时上屏和存档 |

检查（在仓库根目录，**先打开 Docker Desktop**）：

```bash
bash day19-linux-pipes-redirection/check.sh
```

check.sh 会把你的脚本复制一份，放进 `ubuntu:24.04` 容器里运行，再逐条比对输出，不会弄脏你的目录。练习 3 还会换一份完全不同的日志再跑一遍，写死数字过不了。

做完后：

```bash
git add .
git commit -m "day19 pipes and redirection"
git push
```

提交前记得把练习时生成的 `out/` 目录、练习 2 留下的 `sort` 文件删掉（或者在仓库的 `.gitignore` 里加一行 `out/`）。
