# Day 13 参考答案（先自己做，check.sh 全过之后再看）

---

## 练习 1：ex1_view.sh

```bash
echo "--- 1 ---"
head -n 5 data/app.log

echo "--- 2 ---"
tail -n 3 data/app.log

echo "--- 3 ---"
grep -n 'ERROR' data/app.log

echo "--- 4 ---"
grep -c 'ERROR' data/app.log

echo "--- 5 ---"
wc -l < data/app.log

echo "--- 6 ---"
grep -i 'timeout' data/app.log
```

为什么这样写：

- **`-n 5` 写全**：`head -5` 这种老写法也能跑，但 `-n 5` 意思明确，是 POSIX 标准写法，评审时没人会问。
- **第 4 题用 `grep -c`**：一个进程搞定；`grep ... | wc -l` 能跑出同样的数字，但 shellcheck 报 **SC2126**，check.sh 第 1 步**会判失败**。
- **第 5 题用 `wc -l < 文件`**：只输出数字，直接能塞进变量。`wc -l data/app.log` 输出 `30 data/app.log`，check.sh **会判失败**并提示你带了文件名。
- **模式加单引号**：`grep ERROR 文件` 今天也能跑（ERROR 里没有特殊字符），但哪天模式里有 `$` 或 `*` 就会被 shell 先吃掉。习惯比侥幸重要。

捷径点名：
- `cat data/app.log | head -n 5`：能跑、结果对，**新版 shellcheck 默认不报、check.sh 不会判失败**，但多启一个进程，评审会说「useless use of cat」。别养成。

---

## 练习 2：ex2_fix.sh

```bash
echo "--- 1 ---"
grep 'WARN' data/app.log                     # BUG 1：模式在前，文件在后

echo "--- 2 ---"
tail -n +2 data/users.csv                    # BUG 2：+2 = 从第 2 行开始到结尾

echo "--- 3 ---"
grep -c 'FATAL' data/app.log || true         # BUG 3：0 匹配时退出码 1，用 || true 吞掉

echo "--- 4 ---"
grep -v '^#' data/app.conf | grep -v '^$'    # BUG 4：^ 锚定行首，只删注释行
```

为什么这样写：

- **BUG 1**：`grep data/app.log 'WARN'` 被理解为「在名叫 WARN 的文件里找 data/app.log」，文件不存在 → 退出码 2 → `set -e` 退出。
- **BUG 2**：`tail -n 2` 是「最后 2 行」，只输出 carol 和 dave；`-n +2` 才是「跳过第 1 行」。
- **BUG 3**：
  - `|| true`：退出码变 0，`grep -c` 已打印的 `0` 保留 → 正确。
  - `|| echo 0`：输出 `0` 两次，check.sh **会判失败**（并告诉你是两个 0）。
  - `|| :`：和 `|| true` 等价（`:` 是内置的空命令），也能过检查；但 `true` 可读性更好，团队里更常见。
- **BUG 4**：`grep -v '#'` 删掉所有**包含** `#` 的行，把 `max_conn=200   # tuned 2026-11` 也删了；`'^#'` 只删**以 # 开头**的。

进阶（知道就行，不考）：一条命令同时去掉注释和空行可以写 `grep -Ev '^(#|$)' data/app.conf`。两段管道的写法更好读，初学阶段用它完全没问题。

---

## 练习 3：ex3_triage.sh（TODO 部分）

```bash
total=$(wc -l < "${LOG}")
errors=$(grep -c 'ERROR' "${LOG}" || true)
warns=$(grep -c 'WARN' "${LOG}" || true)

echo "总行数: ${total}"
echo "ERROR 行数: ${errors}"
echo "WARN 行数: ${warns}"

if [[ "${errors}" -eq 0 ]]; then
  last_error="无"
else
  last_error=$(grep 'ERROR' "${LOG}" | tail -n 1)
fi
echo "最后一条 ERROR: ${last_error}"

if [[ "${errors}" -ge 3 ]]; then
  echo "结论: CRITICAL"
  exit 2
elif [[ "${errors}" -ge 1 ]]; then
  echo "结论: WARNING"
  exit 1
else
  echo "结论: OK"
  exit 0
fi
```

为什么这样写：

- **`|| true` 必须有**：隐藏日志 B 里 0 条 ERROR、0 条 WARN，没有 `|| true` 的话脚本在 `errors=` 那行就退出了（退出码 1），check.sh 会提示「脚本中途退出了」。
- **`"${LOG}"` 加双引号**：路径里一旦有空格，不加引号就会被拆成两个参数；不加 shellcheck 报 SC2086，**check.sh 判失败**。
- **先判断 errors 是不是 0，再取最后一条**：`set -o pipefail` 下，0 条 ERROR 时 `grep | tail` 整条管道失败，脚本会死。先判断就避开了。
- **if 先判断大的**：如果先写 `-ge 1`，6 条 ERROR 也会先命中 WARNING，永远到不了 CRITICAL。check.sh 会精确提示「只有结论错了」。
- **用退出码表达严重程度**：0/1/2 = OK/WARNING/CRITICAL 是 Nagios 插件规范，Zabbix、Datadog、Sensu 的自定义检查脚本都认这个约定。你的脚本将来可以直接接进监控。

捷径点名：
- 把 `total=30`、`errors=6` 写死：对 data/app.log 能过，**两份隐藏日志一定失败**。
- `errors=$(grep 'ERROR' "${LOG}" | wc -l)`：没匹配时 grep 返回 1，pipefail 让管道失败，脚本退出；就算加了 `|| true` 也会被 shellcheck 报 SC2126，**判失败**。
- 结论那段写成 `[[ ... ]] && { echo ...; exit 2; }` 一串：能跑，但三档逻辑挤在一起很难读，if/elif/else 才是团队里看得懂的写法。

---

## 面试题

### 1. 「线上服务突然报 500，你登上服务器后，怎么用命令行从日志里找原因？」

参考回答（按顺序讲，体现思路）：

1. **先看最新的**：`tail -n 100 app.log` 看最后的日志，确认错误是不是还在发生；需要的话 `tail -F app.log` 实时跟，同时复现问题。
2. **量化**：`grep -c 'ERROR' app.log` 看有多少条，判断是偶发还是大面积。
3. **定位第一次出现**：`grep -n 'ERROR' app.log | head -n 1`，第一条错误往往最接近根因，后面的多半是连锁反应。
4. **看上下文**：`grep -C 5 '关键字' app.log`，错误行之前的几行通常才是原因。再往前多看一点也常有收获：本课日志里 09:16 的 `no space left on device`，早在 09:10 就有一条 `/var usage 85%` 的 WARN 预警。
5. **按关联 ID 串起来**：`grep 'req-1007' app.log` 把同一个请求的所有日志拉出来。
6. **大文件用 less**：`less app.log` 里 `/ERROR` 搜、`n` 跳下一个，不要 `cat` 几个 GB 的文件。

加分点：提到日志轮转（`app.log.1`、`.gz` 可以用 `zgrep`）、`journalctl -u 服务名`（systemd 服务，Linux 第 9 课）、以及日志集中化（ELK / Azure Log Analytics + KQL）——单机 grep 是基本功，生产环境更多是在集中平台上查。

### 2. 「grep 没有匹配时退出码是多少？在 `set -e` 的脚本里会出什么问题，怎么处理？」

参考回答：

- grep 退出码：**0 = 找到，1 = 没找到，2 = 出错**（如文件不存在）。
- 在 `set -e` 的脚本里，「没找到」的退出码 1 会被当成失败，脚本直接退出——这是生产脚本里非常常见的隐蔽 bug：测试时日志里刚好有匹配，一上线某天没匹配就挂了。
- 处理：
  - 只想要结果、不关心有没有匹配：`grep -c 'X' 文件 || true`。
  - 想根据「有没有匹配」走不同分支：把 grep 放进 `if`，`if grep -q 'X' 文件; then ...; fi`。`-q` 表示安静模式，不输出，只用退出码；放在 `if` 条件里的命令失败不会触发 `set -e`。
  - 管道里加了 `set -o pipefail` 时，管道中任何一段的 grep 没匹配都会让整条管道失败，要同样处理。
- 加分点：区分 1 和 2——`|| true` 会把「文件不存在」这种真错误也吞掉。严格的写法是判断退出码：`rc=0; grep ... || rc=$?; if [[ "${rc}" -ge 2 ]]; then echo "grep 出错" >&2; exit 1; fi`。
