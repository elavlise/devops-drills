# Day 19 参考答案 · 做完再看

先让 `check.sh` 全过，再来对答案。

---

## 练习 1：`ex1-redirect.sh`

```bash
grep ERROR data/app.log > out/errors.txt                          # TODO 1
grep WARN data/app.log >> out/errors.txt                          # TODO 2
wc -l < out/errors.txt                                            # TODO 3
bash data/noisy.sh > out/noisy-out.txt 2> out/noisy-err.txt       # TODO 4
bash data/noisy.sh 2>/dev/null                                    # TODO 5
```

为什么这样写：

- **TODO 1 用 `>`**：保证每次运行都从一个干净的文件开始。如果第一条也用 `>>`，脚本每跑一次文件就多一份，越跑越长。
- **TODO 2 用 `>>`**：接在 ERROR 行后面，不清空。
- **TODO 3 用 `<`**：`wc` 从 stdin 读，不知道文件名，所以只输出数字。
- **TODO 4**：`>` 管 1 号通道，`2>` 管 2 号通道，两者互不影响，可以写在同一行。
- **TODO 5**：`/dev/null` 吞掉 stderr，屏幕上只剩正常输出。

**能跑但不规范 / 会被判失败的写法：**

- `grep -E 'ERROR|WARN' data/app.log > out/errors.txt` 一条搞定：能跑，但 ERROR 和 WARN 会按原日志顺序交错，不是「先 ERROR 后 WARN」。**check.sh 判失败。**
- `wc -l out/errors.txt`：输出 `5 out/errors.txt`，带文件名。**check.sh 判失败。**
- TODO 5 写成 `bash data/noisy.sh 2> /dev/null`（`>` 后面多个空格）：完全正确，空格不影响。

---

## 练习 2：`ex2-fix.sh`

```bash
grep ERROR data/app.log > out/report.txt
grep WARN data/app.log >> out/report.txt          # BUG 1：第二条改 >>

grep ERROR data/app.log | sort                    # BUG 2：> 改 |

bash data/noisy.sh > out/all.txt 2>&1             # BUG 3：2>&1 挪到最后

echo "start" | tee out/run.log
echo "done" | tee -a out/run.log                  # BUG 4：第二个 tee 加 -a
```

逐个解释：

1. **BUG 1**：第二个 `>` 先把文件清空再写 WARN，ERROR 行就没了。
2. **BUG 2**：`>` 后面是文件名，所以 `> sort` 的意思是「把输出写进一个叫 sort 的文件」，而不是交给 sort 命令。要交给命令，得用 `|`。shellcheck 报 `SC2238` 就是在提醒这个。
3. **BUG 3**：重定向从左往右生效。`2>&1 > out/all.txt` 的执行过程是：
   - 先执行 `2>&1`：此时 1 号通道还指着屏幕，所以 2 号也指向屏幕；
   - 再执行 `> out/all.txt`：只有 1 号改到了文件。
   
   结果 stderr 留在屏幕上。shellcheck 报 `SC2069`。
4. **BUG 4**：`tee` 默认覆盖写，和 `>` 一样。要追加得加 `-a`。

**会被判失败的写法：**

- BUG 2 改成 `sort <(grep ERROR data/app.log)` 这类写法（进程替换）：能跑，但不是今天要练的东西。**check.sh 要求用 `grep ERROR data/app.log | sort`，判失败。**
- BUG 4 改成第二行 `echo "done" >> out/run.log`：文件内容对了，但屏幕上不会出现 done。**check.sh 判失败（屏幕输出不对）。**

---

## 练习 3：`ex3-report.sh`

```bash
total=$(wc -l < "$log")                                            # TODO 1

errors_5xx=$(cut -d' ' -f9 "$log" | grep -c '^5')                  # TODO 2

{
  echo "== 访问日志报告 =="
  echo "总请求数: $total"
  echo "5xx 错误数: $errors_5xx"
  echo "Top 3 IP:"
  cut -d' ' -f1 "$log" | sort | uniq -c | sort -rn | head -n 3     # TODO 3

  echo "404 路径:"
  grep ' 404 ' "$log" | cut -d' ' -f7 | sort -u                    # TODO 4

} | tee "$report"                                                  # TODO 5
```

为什么这样写：

- **TODO 1**：`$( )` 抓输出，`<` 让 `wc` 只给数字。`"$log"` 要加引号（路径里可能有空格）。
- **TODO 2**：先用 `cut` 只取状态码这一列，再用 `grep -c '^5'` 数以 5 开头的行。只取一列再匹配，不会误伤：比如响应大小正好是 `500` 的行，整行 grep `500` 就会被错算进去。
- **TODO 3**：经典 Top N 管道。`uniq -c` 前必须先 `sort`，因为它只合并相邻的重复行。
- **TODO 4**：`' 404 '` 前后各带一个空格，避免匹配到路径或大小里碰巧出现的 404（比如 `/page404` 或大小 `14040`）。`sort -u` 一步完成排序加去重。
- **TODO 5**：`{ }` 把整块输出合成一股，一次交给 `tee`，屏幕和文件拿到的内容完全一样。

**能跑但不规范 / 会被判失败的写法：**

- `total=$(cat "$log" | wc -l)`：结果对，但这是「无用的 cat」。部分 shellcheck 版本会报 `SC2002`，代码评审也会被指出。`check.sh` 判不判失败取决于你装的 shellcheck 版本。
- `errors_5xx=$(cut -d' ' -f9 "$log" | grep '^5' | wc -l)`：结果对，但 shellcheck 报 `SC2126`（应该用 `grep -c`）。**check.sh 判失败。**
- `total=20` 写死数字：**check.sh 判失败**（换一份日志就露馅）。
- 不用 `{ }`，每行都写 `| tee -a "$report"`：能凑出正确结果，但第一次运行前得先清空文件，否则会越跑越长。**check.sh 判失败**（要求 `} | tee`）。
- `grep ' 404 ' "$log" | cut -d' ' -f7 | sort | uniq`：和 `sort -u` 结果一样，可以。

一个真实脚本要注意、但本课不考的点：如果日志里一个 5xx 都没有，`grep -c` 会输出 0，但退出码是 1，在 `set -e` 下脚本会直接退出。本课数据保证有匹配；Shell 第 6 课讲怎么处理这种「找不到也算正常」的情况。

---

## 面试题

### Q1：`cmd > file 2>&1` 和 `cmd 2>&1 > file` 有什么区别？

**答：** 重定向从左往右依次执行，`2>&1` 的意思是「把 2 号通道指向 1 号通道**当前**指向的地方」。

- `cmd > file 2>&1`：先把 stdout 指向 file，再让 stderr 跟着 stdout，**两者都进 file**。
- `cmd 2>&1 > file`：先让 stderr 跟着 stdout（此时 stdout 还是终端），所以 stderr 指向终端；然后 stdout 改到 file。结果 **stdout 进文件，stderr 留在终端**。

延伸可以补充：bash 的 `&> file` 等价于第一种写法；在 cron 任务或 CI 里收集完整日志时，一定要用第一种，否则错误信息会丢。

### Q2：给你一个 nginx access.log，怎么找出访问次数最多的前 10 个 IP？

**答：**

```bash
cut -d' ' -f1 access.log | sort | uniq -c | sort -rn | head -n 10
```

（用 `awk '{print $1}' access.log` 代替 `cut` 也是常见写法，Shell 第 5 课会学。）

逐步说明：

1. 取第一列（IP）；
2. 排序，让相同 IP 相邻——`uniq` 只合并相邻的重复行；
3. `uniq -c` 计数；
4. `sort -rn` 按次数从大到小；
5. 取前 10。

加分点：
- 日志很大时，可以先用 `grep` 按时间段过滤，减少后面要排序的数据量；
- 日志滚动后（`.gz` 文件）可以用 `zcat access.log.*.gz | cut ...` 一起统计；
- 线上值班时先 `tail -n 100000` 只看最近一段，比全量分析快得多。
