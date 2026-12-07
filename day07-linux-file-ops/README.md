# Day 7/90 · Linux 第 2/15 课 · 文件与目录操作（mkdir / cp / mv / rm / find）

预计用时：30–45 分钟

---

## 为什么要学

凌晨两点磁盘告警 95%，你 SSH 上去第一件事就是：`find` 找出哪些日志又大又旧 → `cp -a` 先备份 → `mv` 归档 → `rm` / `find -delete` 清理。部署时建目录骨架（`mkdir -p`）、改配置前留 `.bak`（`cp`）、发布时切换版本目录（`mv`）也全是这几个命令。

这几个命令就是运维的「手」。手不稳的人，一条 `rm -rf` 就能把生产环境删掉——所以今天不光要会用，还要养成**安全的写法**。

---

## 知识点详解

### 1. 练习环境与「看结果」

所有命令都在 ubuntu 容器里练，不碰你的 Mac。在 `devops-drills/day07-linux-file-ops` 目录里执行：

```bash
docker run -it --rm -v "$PWD":/work -w /work ubuntu:24.04 bash
```

进容器后先建个空地方随便折腾：

```bash
mkdir -p /tmp/play
cd /tmp/play
```

做完操作，用这条命令看当前目录下的完整结构（ubuntu 镜像里没有 `tree`，用 `find` 代替）：

```bash
find . | sort
```

- `find .`：列出当前目录（`.`）下的所有文件和目录，一层层往下钻
- `| sort`：把结果排个序，好看（`|` 管道在 Linux 第 4 课详讲，今天照抄就行）

复习一下第 1 课：`/tmp/play/a.txt` 是**绝对路径**（从 `/` 开始），`a.txt` 或 `logs/a.log` 是**相对路径**（从当前目录开始）。今天所有练习脚本都是先 `cd` 到练习目录，再用相对路径操作。

---

### 2. mkdir：建目录

```bash
mkdir logs                 # 建一个目录 logs
mkdir a b c                # 一次建三个：a、b、c
mkdir app/config           # ✗ 报错！如果 app 还不存在
mkdir -p app/config        # ✓ -p：父目录不存在就顺便建上；已经存在也不报错
```

逐行解释：
- `mkdir 目录名`：建一个目录。父目录必须已经存在，目标目录必须还不存在，否则报错。
- `-p`（parents）：两件事——①自动建好路径上缺的父目录；②目录已存在时安静跳过，不报错。

**生产规则：脚本里建目录一律写 `mkdir -p`。** 因为脚本会被重复执行，第二次运行时目录已经存在，不带 `-p` 就会报错，在 `set -e` 下整个脚本直接停掉。

**花括号展开 `{a,b,c}`**：这是 bash 的功能，不是 mkdir 的。bash 在执行命令前，先把花括号「展开」成多个词：

```bash
echo app/{config,logs}           # bash 先展开成：echo app/config app/logs
mkdir -p app/{config,logs,data}  # 等价于：mkdir -p app/config app/logs app/data
mkdir -p app/{config,data/cache} # 花括号里也可以写多级路径：app/config  app/data/cache
```

- 逗号两边**不能有空格**：`{a, b}` 不会展开，会被当成两个奇怪的参数。
- 花括号**不能放在引号里**：`"app/{a,b}"` 不会展开。要和变量一起用时写成 `"$DIR"/{a,b}`——变量加引号，花括号留在外面。
- 拿不准时先用 `echo` 看一眼展开结果，再换成真正的命令。这是好习惯。

---

### 3. touch：创建空文件

```bash
touch app.log                  # 文件不存在 → 新建一个空文件
touch app.log                  # 文件已存在 → 不改内容，只把「修改时间」更新成现在
touch a.txt b.txt c/d.txt      # 一次建多个；c 目录必须已存在
touch -d "30 days ago" old.log # 把修改时间设成 30 天前（练习 3 用它造「旧文件」）
```

`touch` 本意是「摸一下」更新时间戳，顺带能建空文件，所以常被用来建空文件。

---

### 4. cp：复制

```bash
cp app.conf app.conf.bak      # 文件 → 新文件名：复制一份叫 app.conf.bak
cp app.conf backup/           # 文件 → 已存在的目录：放进去，名字不变（backup/app.conf）
cp a.txt b.txt backup/        # 多个文件 → 目录：最后一个参数必须是目录
cp -r app app-backup          # ✓ 复制目录必须加 -r（recursive，递归）
cp -a app app-backup          # ✓ -a（archive）= -r + 保留修改时间、权限、属主等属性
```

逐行解释：
- `cp 源 目标`：最后一个参数是目标，前面的都是源。
- 不加 `-r` 复制目录会报：`cp: -r not specified; omitting directory 'app'`，退出码非 0。
- `-r` 复制出来的文件，修改时间是「现在」；`-a` 会保留原来的时间。**做备份一律用 `-a`**——否则备份里所有文件都变成「今天修改的」，你再也分不清哪些是旧文件，按时间清理的脚本也会全部判错。

**⚠️ 目录复制最大的坑：目标存在与否，结果完全不同。**

```bash
cp -r app app-backup   # app-backup 不存在 → 得到 app-backup/config ...（复制品就叫 app-backup）
cp -r app app-backup   # 再跑一次！app-backup 已存在 → 得到 app-backup/app/config ...（套了一层）
```

所以备份脚本开头往往要先清空/确认目标不存在（练习脚本开头的 `rm -rf "${WORK:?}"` 就是干这个的）。

其他常用选项（了解即可）：`-i` 覆盖前询问；`-n` 目标已存在就不覆盖；`-v` 打印每个复制的文件。

---

### 5. mv：移动 / 改名

Linux 里「改名」和「移动」是同一个命令：

```bash
mv app.log app-2026-12-07.log   # 同一目录内 → 改名
mv app.log archive/             # 目标是已存在的目录 → 移进去，名字不变
mv a.log b.log archive/         # 多个文件 → 目录
mv old-dir new-dir              # 目录也直接 mv，不需要 -r
```

- `mv` 移动目录**不需要 `-r`**（它只是改了一下「这个目录挂在哪」，不是一个个文件搬）。
- `mv` 会**静默覆盖**同名目标文件，不提示。怕覆盖就加 `-n`（不覆盖）或 `-i`（询问）。
- 同样有「目标目录存在与否」的问题：`mv a b` 里如果 `b` 是已存在的目录，`a` 会被移进 `b` 里面，而不是改名成 `b`。

---

### 6. rm / rmdir：删除（没有回收站！）

```bash
rm app.log              # 删文件
rm a.log b.log          # 删多个
rm -r tmp               # 删目录及里面的所有东西（recursive）
rm -rf tmp              # -f（force）：不存在也不报错、不询问
rmdir empty-dir         # 只能删【空】目录，非空会报错——反而是一种保护
```

- 不加 `-r` 删目录会报：`rm: cannot remove 'tmp': Is a directory`。
- Linux 的 `rm` **没有回收站**，删了就没了。

**生产规则：变量拼路径做删除时，用 `${VAR:?}`。**

```bash
DIR=""                 # 假设变量因为某种原因是空的（拼写错误、没传参……）
rm -rf "$DIR/"         # 展开成 rm -rf "/"  ← 灾难
rm -rf "${DIR:?}/"     # 变量为空时，bash 直接报错退出，rm 根本不会执行
```

`${DIR:?}` 的意思是：「DIR 为空或没定义就立刻报错」。今天所有练习脚本开头的 `rm -rf "${WORK:?}"` 就是这个写法。shellcheck 看到 `rm -rf "$VAR/..."` 会报 **SC2115** 要求你改成这种写法。

**删除前的好习惯**：先 `ls` 或 `find` 看一眼要删的是什么，确认无误再把命令换成删除。

---

### 7. 引号与通配符 `*`

**空格**：shell 用空格切分参数。文件名里有空格，必须加引号：

```bash
touch "report 2026.txt"          # ✓ 一个文件：report 2026.txt
mv report 2026.txt archive/      # ✗ shell 看到三个参数：report、2026.txt、archive/
mv "report 2026.txt" archive/    # ✓
```

**通配符 `*`**：匹配任意多个字符，由 bash 在执行命令前展开：

```bash
ls *.log                  # 当前目录下所有 .log 结尾的文件
mv incoming/*.log archive/  # incoming 下所有 .log → archive/
```

- `*` 必须在**引号外面**才会展开：`"*.log"` 就是字面上的 `*.log`。
- 变量要加引号，通配符不要加引号：`mv "$SRC"/*.log "$DST"/`。

---

### 8. find：按条件找文件

`find` 是运维最常用的命令之一。格式：

```
find 起点  条件1  条件2 ...  [动作]
```

- **起点**：从哪个目录开始往下找，比如 `logs`、`.`、`/var/log`。
- **条件**：多个条件默认是「并且」（全部满足才算）。
- **动作**：不写的话，默认就是打印路径（`-print`）。

最常用的条件：

```bash
find logs -type f                  # 只要普通文件（f = file）
find logs -type d                  # 只要目录（d = directory）
find logs -name '*.log'            # 名字匹配 *.log（区分大小写）
find logs -iname '*.LOG'           # 同上但不区分大小写
find logs -type f -name '*.log'    # 两个条件都满足：是普通文件 并且 名字以 .log 结尾
find logs -mtime +7                # 修改时间「超过 7 天」
find logs -mtime -1                # 修改时间「1 天以内」
find logs -mmin -30                # 修改时间「30 分钟以内」
find logs -size +100M              # 大于 100M（单位：k、M、G）
find logs -type d -empty           # 空目录
find . -maxdepth 1 -type f         # 只看当前这一层，不往下钻
```

逐个解释关键点：
- **`-name` 后面的通配符必须加单引号**：`-name '*.log'`。不加引号，bash 会先在**当前目录**展开 `*.log`，传给 find 的就变成了具体文件名，结果完全不对。shellcheck 会报 **SC2061**。
- **`-name` 只看名字，不管是文件还是目录**：一个叫 `backup.log` 的目录也会被 `-name '*.log'` 匹配到——所以找文件时要配 `-type f`。练习 3 专门埋了这个坑。
- **`-mtime` 的正负号**：`+7` = 超过 7 天；`-1` = 1 天以内；不带符号的 `7` = 恰好第 7 天（很少用）。严格说 `+7` 是「满 8 天以上」，日常理解成「超过一周」就够了。
- **`-size` 的正负号**同理：`+1M` = 大于 1M，`-1M` = 小于 1M。

---

### 9. find 的动作：`-exec` 和 `-delete`

找到之后，往往要对每个结果做点什么。

**`-exec 命令 {} \;`** —— 对每个找到的文件执行一次命令，`{}` 会被替换成文件路径：

```bash
find logs -type f -name '*.log' -mtime +7 -exec mv {} archive/ \;
```

逐段解释：
- `find logs -type f -name '*.log' -mtime +7`：找出 logs 下超过 7 天的 .log 文件
- `-exec mv {} archive/ \;`：对每个结果执行 `mv 那个文件 archive/`
- `\;`：表示 -exec 的命令到此结束。分号前的 `\` 不能省——不加的话 bash 会把 `;` 当成自己的命令分隔符吃掉，find 就会报 `missing argument to '-exec'`。
- 另一种结尾 `{} +`：把所有结果攒成一批，只执行一次命令（更快），要求 `{}` 紧挨在 `+` 前面。例如 `find logs -name '*.tmp' -exec rm {} +`。像 `mv {} archive/` 这种 `{}` 不在最后的，用 `\;`。

**`-delete`** —— 删除找到的东西：

```bash
find tmp -type f -name '*.tmp' -delete          # 删 tmp 下所有 .tmp 文件
find tmp -type f -name '*.tmp' -print -delete   # 边打印边删，留下记录
find logs -type d -empty -delete                # 删掉所有空目录（会从最深层往上删）
```

**⚠️ find 的条件是从左到右依次判断的，`-delete` 必须放在最后！**

```bash
find tmp -type f -name '*.tmp' -delete   # ✓ 先筛选，满足条件的才删
find tmp -delete -type f -name '*.tmp'   # ✗✗✗ 先删！每个东西都先被删掉，再判断条件——整个 tmp 没了
```

**生产习惯：先预览，再删除。** 第一遍不带 `-delete` 跑一次，确认列出来的正是你想删的，再在**同一条命令末尾**加上 `-delete`。

---

## 今天的练习

| 文件 | 类型 | 内容 |
|---|---|---|
| `ex1_build_layout.sh` | 填空，5 个 TODO，每个 1 行 | mkdir -p + 花括号、touch、cp、cp -r/-a、mv 改名 |
| `ex2_fix_organize.sh` | 改错，4 处 BUG 已标出位置和错误类型 | mkdir -p、引号、cp -r、rm -r |
| `ex3_log_janitor.sh` | 骨架，8 个 TODO，约 10 行 | find 查询（-type/-name/-mtime/-size）、cp -a 备份、-exec mv 归档、-empty -delete、-print -delete |

练习脚本只会在 `/tmp/day07/` 下面操作，不会碰别的地方。在容器里自己试跑：

```bash
bash ex1_build_layout.sh
find /tmp/day07/ex1 | sort
```

## 怎么检查

在 **Mac 终端**（不是容器里）、本课目录下运行：

```bash
bash check.sh
```

check.sh 会：①`bash -n` 查语法 ②`shellcheck` 查规范（要求零警告） ③启动一个 ubuntu:24.04 容器真实运行你的脚本 ④对比最终的目录结构和输出。需要 `brew install shellcheck`，并且 Docker Desktop 在运行。

shellcheck 今天可能会报的：
- **SC2061**：`find -name *.log` 没给通配符加引号 → 改成 `-name '*.log'`
- **SC2115**：`rm -rf "$VAR/xxx"` → 改成 `rm -rf "${VAR:?}/xxx"`
- **SC2035**：`rm *.log` 这种以 `*` 开头的通配符 → 写成 `rm ./*.log`（防止文件名以 `-` 开头被当成选项）

---

## 常见坑

1. **`mkdir` 不加 `-p`**：父目录不存在就报错；脚本第二次运行时目录已存在也报错。脚本里一律 `mkdir -p`。
2. **`cp -r` 目标已存在会多套一层**：`cp -r app app-backup` 第二次运行得到 `app-backup/app/`。备份前要确认目标不存在。
3. **备份用了 `cp -r` 而不是 `cp -a`**：修改时间全变成「现在」，后面按时间找旧文件的逻辑全部失效。
4. **`find -name *.log` 不加引号**：bash 抢先展开通配符，结果时对时错——在空目录里测试正常，换个目录就出错，最难查。
5. **`-delete` 写在条件前面**：`find tmp -delete -name '*.tmp'` 会把 tmp 整个删掉。永远先不带 `-delete` 预览一遍，再把 `-delete` 加在**最后**。

---

做完后：

```bash
git add .
git commit -m "day07 文件与目录操作"
git push
```
