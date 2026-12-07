# Day 7 参考答案 —— 自己做完、check.sh 全绿之后再看

---

## 练习 1：ex1_build_layout.sh

```bash
# TODO 1
mkdir -p app/{config,logs,data/cache}

# TODO 2
touch app/config/app.conf app/logs/app.log

# TODO 3
cp app/config/app.conf app/config/app.conf.bak

# TODO 4
cp -a app app-backup

# TODO 5
mv app/logs/app.log app/logs/app-2026-12-07.log
```

为什么这样写：
- **TODO 1**：`-p` 让 `app` 不存在时自动建出来；花括号由 bash 展开成三个路径，一条命令搞定。`data/cache` 这种多级路径可以直接写进花括号。
- **TODO 4**：`cp -a` 是做备份的标准写法，保留时间和权限。`cp -r` 也能通过本题（本题只查目录结构），但养成习惯：**备份就用 `-a`**。
- **顺序**：TODO 4 在 TODO 5 之前，所以备份里还是旧名字 `app.log`——这正是「改动前先备份」的意义：备份保存的是改动前的状态。如果先改名再备份，check.sh 会提示你「app-backup 里也被改名了」。

捷径与代价：
- 写 4 条 `mkdir`（`mkdir app`、`mkdir app/config`……）能建出同样的结构，但 check.sh 会判 TODO 1 失败——题目要求一条 `mkdir -p` + 花括号。真实工作里多条 `mkdir` 也不算错，只是啰嗦；不加 `-p` 才是真问题（脚本重复执行会报错）。

---

## 练习 2：ex2_fix_organize.sh

```bash
# BUG 1：父目录不存在 → 加 -p
mkdir -p archive/2026/12

# BUG 2：文件名有空格 → 整个路径加双引号
mv "incoming/report 2026.txt" archive/2026/12/

# BUG 3：复制目录 → 加 -r（或 -a）
cp -r incoming/configs archive/2026/12/

# BUG 4：删除目录 → 加 -r
rm -r incoming/tmp
```

为什么这样写：
- **BUG 2**：引号要把**整个路径**括起来。`incoming/"report 2026.txt"` 也能用（引号只需要盖住空格那段），但可读性差，团队规范一般是整段加引号。
- **BUG 3**：题目要的是「复制」，原目录要保留。改成 `mv` 能跑通，但 `incoming/configs` 会消失，check.sh 会判失败。
- **BUG 4**：这里用 `rm -r` 而不是 `rm -rf`。`-f` 会吞掉「文件不存在」的错误——目录本该存在却不存在时，你希望脚本报错让你知道，而不是悄悄继续。**`-f` 只在「不存在也没关系」时才加**（比如练习开头的清空操作）。
- 如果路径里用了变量，比如 `rm -r "$WORK/incoming/tmp"`，生产写法是 `rm -r "${WORK:?}/incoming/tmp"`。

---

## 练习 3：ex3_log_janitor.sh

```bash
echo "== 1. 所有 .log 文件 =="
find logs -type f -name '*.log'

echo "== 2. 超过 7 天没修改过的 .log 文件 =="
find logs -type f -name '*.log' -mtime +7

echo "== 3. 最近 1 天内修改过的 .log 文件 =="
find logs -type f -name '*.log' -mtime -1

echo "== 4. 大于 1M 的文件 =="
find logs -type f -size +1M

echo "== 5. 备份 =="
mkdir -p backup
cp -a logs backup/logs-before

echo "== 6. 归档旧日志 =="
mkdir -p archive
find logs -type f -name '*.log' -mtime +7 -exec mv {} archive/ \;

echo "== 7. 删除 logs 下的空目录 =="
find logs -type d -empty -delete

echo "== 8. 删除 tmp 下的 .tmp 文件 =="
find tmp -type f -name '*.tmp' -print -delete
```

为什么这样写：
- **TODO 1**：`-type f` 不能省。环境里有个叫 `backup.log` 的**目录**，不加 `-type f` 它会混进结果——真实服务器上 `xxx.log/` 这种目录（日志轮转工具建的）并不少见。
- **TODO 4**：没有 `-name` 限制，所以 `readme.txt` 也算进去。磁盘告警时你要找的是「谁占地方」，不只是日志。
- **TODO 5**：必须用 `cp -a`。用 `cp -r` 的话，备份里所有文件都变成「今天修改」，check.sh 会判失败（它专门检查备份里 30 天前的 4 个文件是否还是 30 天前）。
- **TODO 6**：`-exec mv {} archive/ \;` 每个文件执行一次 mv。这里不能直接写 `{} +`，因为 `+` 要求 `{}` 紧挨在它前面，而 mv 的目标目录在最后。GNU 的 `mv -t archive/ {} +` 能批量执行，但 macOS 的 mv 没有 `-t`，入门阶段用 `\;` 就够了。
- **TODO 7**：`-delete` 会自动从最深层往上处理，所以「删掉一个空目录后，它的父目录也变空了」这种情况也能一次删干净。
- **TODO 8**：`-print -delete` 的顺序是「先打印、再删除」，删了哪些一目了然，日志里也留了记录。

捷径与代价：
- **`-name *.log` 不加引号**：在这个练习目录里碰巧能跑出正确结果（当前目录下没有 .log 文件，bash 展开不了，就原样传给 find），但 shellcheck 会报 SC2061，check.sh 判失败。换到一个当前目录就有 .log 文件的地方，结果会悄悄出错——最难查的那种 bug。
- **TODO 6 手写三条 mv**：能跑出同样结果，但 check.sh 判失败。真实服务器上有几千个旧日志，你不可能一条条手写，而且文件每天在变。
- **TODO 8 用 `rm tmp/*.tmp`**：能用，但没有打印记录；而且 tmp 下要是还有子目录里的 .tmp 文件，`*` 只匹配一层，会漏掉。

---

## 面试题

### Q1：怎样避免 `rm -rf` 误删？说说你在脚本里的做法。

参考回答要点：
1. **变量拼路径时用 `${VAR:?}`**：`rm -rf "${DIR:?}/cache"`，变量为空时直接报错退出，不会变成 `rm -rf /cache` 甚至 `rm -rf /`。shellcheck 的 SC2115 专门查这个。
2. **脚本开头 `set -euo pipefail`**：`-u` 让未定义变量直接报错；`-e` 让前面的 `cd` 失败时脚本停下，不会在错误的目录里执行删除。
3. **先预览再删**：用 `find ... -print` 或 `ls` 确认目标，再在同一条命令末尾加 `-delete`；`-delete` 永远放在最后。
4. **非必要不加 `-f`**：`-f` 会吞掉错误。
5. **能精确就不要宽泛**：用 `find` 带上 `-type`、`-name`、`-mtime` 精确筛选，而不是 `rm -rf 目录/*`。
6. **先备份**（`cp -a`）、权限最小化（不用 root 跑清理脚本）。

### Q2：磁盘快满了，怎么找出 `/var/log` 下 7 天前、大于 100M 的日志并处理掉？

参考回答：

```bash
# 1. 先看：列出符合条件的文件和大小
find /var/log -type f -name '*.log' -mtime +7 -size +100M -exec ls -lh {} +

# 2. 确认无误后删除，并留下记录
find /var/log -type f -name '*.log' -mtime +7 -size +100M -print -delete
```

加分点：
- 多个条件默认是「并且」；`-mtime +7` 是超过 7 天，`-size +100M` 是大于 100M。
- `-exec ... {} +` 批量执行比 `\;` 快，文件多时差别明显。
- 要注意：**正在被进程写入的日志，删了也不释放空间**（进程还拿着文件句柄）。这种情况应该清空内容（`truncate -s 0 文件`）或让程序重新打开日志。（磁盘与 inode 在 Linux 第 11 课详讲。）
- 长期方案不是手工删，而是配置 **logrotate** 自动轮转、压缩、删除旧日志。
