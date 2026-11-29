# Day 01 参考答案（做完再看）

> 没跑到 5/5 就来看答案，等于没练。先跟 check.sh 的 ✗ 死磕至少 15 分钟。

---

## ex01 目录地图（FHS）

```text
config=/etc
logs=/var/log
user_homes=/home
root_home=/root
user_programs=/usr/bin
admin_programs=/usr/sbin
temp=/tmp
devices=/dev
process_info=/proc
third_party_software=/opt
```

要点：
- `root_home` 是 `/root`，**不是** `/home/root`。root 的家目录单独放，是因为 `/home` 有可能挂在另一块盘上，那块盘挂不上时 root 仍要能登录修系统。
- `user_programs` 写 `/bin` 在 Ubuntu 24.04 上「效果一样」（`/bin` 是指向 `usr/bin` 的链接），但 check 判错，因为真实位置是 `/usr/bin`。面试和写文档时说真实位置。
- `/usr/local/bin` vs `/opt`：`/usr/local` 是「按 FHS 结构散开装」（bin、lib、share 分开放），`/opt/<软件名>` 是「整包放一个目录」。两种都常见，看软件自己的习惯。

---

## ex02 cd / pwd 走一圈

```bash
#!/usr/bin/env bash
set -euo pipefail

cd /

cd /var/log
pwd

cd ../lib
pwd

cd ~
pwd

cd -

cd ../..
pwd
```

逐行解释：
- `cd /var/log`：原来的 `cd var/log` 是相对路径，只是因为上一行 `cd /` 才碰巧正确。题目要的是「不依赖起点」——绝对路径。这就是脚本里路径写法的核心原则：**你不能假设脚本从哪里被调用**。
- `cd ../lib`：`..` 回到 `/var`，再进 `lib`。
- `cd ~`：`~` 由 shell 展开为 `$HOME`。容器里是 root，所以是 `/root`。单写 `cd` 效果一样，但题目要求显式用 `~`。
- `cd -`：回到 `OLDPWD`（`/var/lib`），并自动打印。后面再 `pwd` 就会多一行。
- `cd ../..`：`/var/lib` → `/var` → `/`。

**捷径点名**：`echo /var/log` 也能让输出看起来正确，但那是打印一个字符串，脚本根本没移动——之后任何依赖当前目录的命令都会在错的地方执行。check 禁止 echo 就是为了这个。

关于 `set -euo pipefail`（Shell 课第 1 课细讲，先知道意思）：
- `-e`：任何命令失败就立刻退出，别带着错误继续往下跑（比如 `cd` 失败了还接着 `rm`，就是灾难）。
- `-u`：用到没定义的变量就报错，而不是悄悄当成空字符串。
- `-o pipefail`：管道里任何一段失败，整个管道算失败。

---

## ex03 手算相对路径

```text
q1=..
q2=.ssh
q3=../sites-available
q4=../../shared/config
q5=../../bin
q6=.
```

用「共同前缀」法逐题验算：

| 题 | 起点 | 终点 | 共同前缀 | 起点多出几层 → `..` 个数 | 接上 | 答案 |
|---|---|---|---|---|---|---|
| 1 | /var/log/nginx | /var/log | /var/log | 1（nginx） | 无 | `..` |
| 2 | /home/deploy | /home/deploy/.ssh | /home/deploy | 0 | .ssh | `.ssh`（或 `./.ssh`） |
| 3 | /etc/nginx/sites-enabled | /etc/nginx/sites-available | /etc/nginx | 1 | sites-available | `../sites-available` |
| 4 | /srv/app/releases/v2 | /srv/app/shared/config | /srv/app | 2（releases/v2） | shared/config | `../../shared/config` |
| 5 | /usr/local/bin | /usr/bin | /usr | 2（local/bin） | bin | `../../bin` |
| 6 | /opt/app | /opt/app | 全部 | 0 | 无 | `.` |

第 5 题最容易错成 `../bin`——那会到 `/usr/local/bin`（`/usr/local/bin` → 上一级 `/usr/local` → 进 `bin` = 原地）。

第 3 题是真实场景：Debian/Ubuntu 的 nginx 把站点配置写在 `sites-available/`，再用符号链接放进 `sites-enabled/` 来启用。建链接时 `ln -s ../sites-available/mysite mysite` 用相对路径，好处是整个 `/etc/nginx` 被复制/挂载到别处时链接仍然有效。

---

## ex04 程序在哪

```bash
#!/usr/bin/env bash
set -euo pipefail

command -v ls

readlink -f /bin

ls -A /etc/skel

cd /bin
pwd
pwd -P
```

- `command -v ls`：POSIX 标准、shell 内置，脚本里检查「某个工具装了没有」的标准写法是
  `if ! command -v terraform >/dev/null 2>&1; then echo "请先安装 terraform" >&2; exit 1; fi`
  （你今天的 check.sh 里就有这个写法，回去看看。）
  **捷径点名**：`which ls` 在 Ubuntu 上也能输出同样结果，但 `which` 是外部程序，各系统实现不一致、找不到时的退出码和输出也不统一，写进脚本就是埋雷。
- `readlink -f /bin`：`-f` 一路解析所有链接并给出绝对路径。不加 `-f` 只输出链接里写的原文 `usr/bin`（相对的）。
  **注意可移植性**：老版本 macOS 自带的 BSD `readlink` 不支持 `-f`。需要跨平台时用 `realpath`，或者在 Linux 容器里执行——这也是为什么我们在容器里练。
- `ls -A`：`-a` 会多出 `.` 和 `..` 两行，在脚本里遍历文件时这两项几乎永远是你不想要的。
- `pwd` 默认就是 `-L`（逻辑路径）。`pwd -P` 才显示物理位置 `/usr/bin`。

---

## ex05 小实战：on-call 找日志和配置

```bash
#!/usr/bin/env bash
set -euo pipefail

cd "$DRILL_ROOT/opt/myapp/bin"

cd ../../../var/log/myapp
pwd

cd ../../../etc/myapp
pwd

cd -

ls -1

realpath ../../../etc/myapp/app.conf
```

- 从 `opt/myapp/bin` 回到「根」要上 3 级（bin → myapp → opt → 根），所以是 `../../../`，然后往下走 `var/log/myapp`。
- 从 `var/log/myapp` 到 `etc/myapp` 也是上 3 级再下去。
- `cd -` 自己打印，不要再 `pwd`。
- `ls -1`：被管道或 `$(...)` 捕获时 `ls` 默认就一行一个，但显式写 `-1` 让读脚本的人一眼看出意图，也不依赖「输出是不是终端」这种隐式行为。
  **再说一句**：生产脚本里**不要**用 `ls` 的输出去做循环处理（文件名有空格、换行就炸），要遍历文件用 `for f in ./*` 或 `find`（Shell 课和 Linux 第 2 课讲）。`ls` 是给人看的。
- `realpath`：不离开当前目录就能把相对路径换算成绝对路径，排障时报给同事「配置文件在 xxx」要给绝对路径，对方才能直接复制。

**真实工作中更好的做法**：真上了一台陌生机器，比起一级级 `cd`，更快的是直接问系统——`systemctl cat myapp` 看服务定义里写的程序路径和配置参数、`ps -ef | grep myapp` 看进程启动命令行、`ls -l /proc/<PID>/cwd` 看进程的工作目录。这些分别在第 7、9 课学。今天先把路径本身练熟。

---

## 面试题

### 面试题 1：绝对路径和相对路径有什么区别？写 cron 任务或者 systemd 服务时应该用哪种，为什么？

**参考答案**：绝对路径以 `/` 开头，从根目录算起，不管当前在哪个目录，指向都固定；相对路径从当前工作目录算起，当前目录一变，指向就变。cron 和 systemd 启动程序时的工作目录、环境变量和你交互登录时不一样（cron 一般从用户家目录启动，`PATH` 也很短；systemd 默认工作目录是 `/`），所以命令、脚本、配置文件、日志路径都应该写**绝对路径**。如果脚本内部确实需要引用「和脚本放在一起的文件」，正确做法是在脚本开头算出脚本自己所在的目录：
`SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"`，再基于它拼路径，而不是依赖调用者站在哪（今天 check.sh 第一行就是这么做的）。

### 面试题 2：一台 Linux 服务器上的某个服务出问题了，你会去哪些目录找线索？

**参考答案**（按顺序说出思路比背目录更加分）：
1. **日志**：`/var/log/` 下该服务自己的目录或文件（如 `/var/log/nginx/error.log`）；用 systemd 管理的服务还要看 `journalctl -u <服务名>`。
2. **配置**：`/etc/<服务名>/`，确认最近有没有被改过（`ls -l` 看修改时间）。
3. **程序本身**：`command -v <命令>` 找可执行文件；第三方软件可能在 `/opt/<软件名>/` 或 `/usr/local/`。
4. **数据与状态**：`/var/lib/<服务名>/`（数据库、docker 等的数据目录），顺便看磁盘是不是满了（`df -h`，第 11 课）。
5. **运行时信息**：`/proc/<PID>/` 看进程的启动参数、打开的文件、工作目录；`/run/` 下常有 pid 文件和 socket。
能讲出「先日志、再配置、再资源」的排障顺序，比只会背 FHS 表更像有经验的人。
