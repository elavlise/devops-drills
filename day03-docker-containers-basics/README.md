# Day 3/90 · Docker 第 1/15 课 · 镜像与容器：run / ps / logs / exec / rm

预计用时：30–45 分钟。开始前确认 Docker Desktop 或 OrbStack 已经启动（`docker info` 不报错）。

---

## 1. 为什么要学

凌晨告警：某个服务挂了。你 SSH 上去，第一件事不是改代码，而是 `docker ps -a` 看容器是不是在反复重启，`docker logs --tail 100` 看它死前说了什么，`docker exec` 进去看配置文件对不对，`docker inspect` 看退出码是 137（被 OOM 杀了）还是 1（程序自己报错）。
这五个命令是 Cloud DevOps 工程师每天都在敲的东西。Dockerfile、compose、Kubernetes 全都建立在"镜像 → 容器 → 生命周期"这套概念之上，这一课没吃透，后面 14 课都是空中楼阁。

---

## 2. 知识点详解

### 2.1 镜像（image）和容器（container）是什么关系

一句话：**镜像是模板，容器是用模板跑起来的实例。**

- **镜像**：一个只读的文件包，里面装着一个精简的操作系统文件 + 程序 + 默认启动命令。它不会"运行"，就像硬盘上的一个安装包。
- **容器**：Docker 拿镜像当底子，在上面盖一层**可写层**，再按默认命令启动一个进程。这个进程就是容器的"命"——**进程退出，容器就停止**。

类比：镜像 = 类（class），容器 = 对象（new 出来的实例）。一个镜像可以同时起 10 个容器，它们共用同一份只读镜像，各自有自己的可写层。

推论（重要）：你在容器里改的文件，只存在于这个容器的可写层里。容器删了（`docker rm`），改动就没了；镜像本身永远不变。

### 2.2 镜像名怎么读

```
docker.io/library/nginx:1.27-alpine
└───┬───┘ └──┬──┘ └─┬─┘ └────┬────┘
 仓库地址   命名空间  名字     tag（版本标签）
```

- 仓库地址省略时默认是 Docker Hub（`docker.io`），官方镜像的命名空间是 `library`，也可省略。所以 `nginx:1.27-alpine` 就是上面那一长串。
- tag 省略时默认是 `latest`。**`latest` 不是"最新稳定版"的意思，只是一个普通的名字，而且会被随时改指向。** 今天拉到的 `nginx:latest` 和三个月后拉到的可能是完全不同的大版本，生产环境的事故经常就是这么来的。所以本训练营一律写死 tag。
- `-alpine` 后缀表示这个镜像基于 Alpine Linux（一个只有几 MB 的极小发行版），体积小。

```bash
docker pull nginx:1.27-alpine   # 从仓库下载镜像到本机（不运行）
docker images                   # 列出本机已有的镜像
docker image rm nginx:1.27-alpine  # 删除本机镜像（有容器在用它时会拒绝）
```

### 2.3 `docker run`：用镜像创建并启动一个容器

`docker run` = `docker create`（建容器）+ `docker start`（启动它），本机没有这个镜像时还会先自动 `pull`。

基本格式：

```
docker run [选项] 镜像 [要在容器里执行的命令 参数...]
```

**选项必须写在镜像名前面**，镜像名后面的所有东西都会被当成"容器里执行的命令"。这是新手最常见的错误之一。

例 1：跑一个一次性命令

```bash
docker run --rm alpine:3.20 echo "hello from container"
```

- `alpine:3.20`：用哪个镜像。
- `echo "hello from container"`：在容器里执行的命令，它会**替换**掉镜像里预设的默认命令。
- `--rm`：容器一退出就自动删除。适合一次性的命令，否则每跑一次就留下一个"尸体"容器。
- 流程：创建容器 → 执行 echo → echo 结束 → 进程退出 → 容器停止 → `--rm` 把它删掉。

例 2：在后台跑一个长期服务

```bash
docker run --detach --name web --publish 127.0.0.1:8080:80 nginx:1.27-alpine
```

逐个解释：

| 选项 | 短写 | 作用 |
|---|---|---|
| `--detach` | `-d` | 后台运行，命令立刻返回并打印容器 ID，不占住终端 |
| `--name web` | | 给容器起名字。不起的话 Docker 会随机起一个（如 `quirky_turing`），脚本里没法引用 |
| `--publish 127.0.0.1:8080:80` | `-p` | 端口映射，格式 `本机IP:本机端口:容器端口`。访问本机 127.0.0.1 的 8080，会被转发到容器的 80 |

端口映射为什么需要：容器有自己独立的网络，nginx 在容器里监听 80，你的 Mac 默认是访问不到的，必须"打个洞"。
`-p 8080:80`（不写 IP）表示监听本机**所有网卡**，同一个 Wi-Fi 下的别人也能访问你的 8080；写成 `127.0.0.1:8080:80` 就只有你自己能访问。开发机上优先用后者。

长选项（`--detach`）和短选项（`-d`）完全等价。**交互式敲命令用短的，写进脚本用长的**——半年后看脚本的人（包括你自己）不用查手册就知道是什么意思。

例 3：进入一个交互式 shell

```bash
docker run --rm -it alpine:3.20 sh
```

- `-i`（`--interactive`）：保持标准输入打开，你敲的字能传进容器。
- `-t`（`--tty`）：分配一个伪终端，这样才有提示符、颜色、能用方向键。
- 两个合起来 `-it`，就是"给我一个能交互的终端"。输入 `exit` 退出，因为加了 `--rm`，容器随即被删除。
- **只有人坐在键盘前的时候才用 `-it`。** 脚本、CI、cron 里没有终端，用了 `-t` 会直接报错：`the input device is not a TTY`（新版本写作 `cannot attach stdin to a TTY-enabled container because stdin is not a terminal`）。

### 2.4 容器的生命周期与 `docker ps`

```
            docker create          docker start
 (镜像) ───────────────▶ created ─────────────▶ running
                                                 │  ▲
                        进程退出 / docker stop    │  │ docker start / restart
                                                 ▼  │
                                               exited ──── docker rm ───▶ （彻底消失）
```

关键点：**容器停止（exited）≠ 容器被删除。** 停止的容器还在磁盘上，它的日志、退出码、可写层的改动都还在，可以 `docker start` 再启动，也可以 `docker logs` 查看它死前的输出。只有 `docker rm` 之后才彻底消失。

```bash
docker ps            # 只列出【正在运行】的容器
docker ps --all      # 列出所有容器，包括已停止的（短写 -a）
docker ps --all --filter "name=^web$"            # 按名字过滤
docker ps --all --format '{{.Names}} {{.Status}}' # 自定义输出格式
```

`--filter "name=web"` 是**子串匹配**（正则），会同时匹配到 `web`、`web-old`、`my-web`。要精确匹配，用 `^` 和 `$` 把它锚住：`name=^web$`。

```bash
docker stop web      # 发 SIGTERM 让进程优雅退出，10 秒后还没退就发 SIGKILL 强杀
docker start web     # 重新启动一个已停止的容器
docker restart web   # stop + start
docker kill web      # 直接 SIGKILL，不给进程收尾的机会（尽量别用）
docker rm web        # 删除一个【已停止】的容器；容器还在运行会报错
docker rm -f web     # 强制删除：运行中也直接杀掉再删（-f = --force）
```

### 2.5 `docker logs`：看容器输出了什么

容器的"日志"就是容器里那个进程写到**标准输出（stdout）和标准错误（stderr）**的内容，Docker 帮你存下来了。

```bash
docker logs web              # 全部日志
docker logs --tail 20 web    # 只看最后 20 行
docker logs --follow web     # 持续跟踪新日志，Ctrl+C 退出（短写 -f）
docker logs --since 10m web  # 最近 10 分钟的
docker logs --timestamps web # 每行前加时间戳（短写 -t）
```

有一个大坑必须现在就搞懂：**`docker logs` 会把容器的 stdout 原样输出到你终端的 stdout，把容器的 stderr 输出到你终端的 stderr。**

- 直接在终端里看，两者都显示在屏幕上，你看不出区别。
- 但一旦用管道 `docker logs web | grep error`，管道只接 stdout，**写在 stderr 里的日志全部绕过了 grep**——而程序的报错恰恰大多写在 stderr。
- 正确写法是先用 `2>&1` 把 stderr 合并到 stdout：`docker logs web 2>&1 | grep error`。`2>&1` 的意思是"把 2 号文件（stderr）指向 1 号文件（stdout）现在指向的地方"，Linux 第 4 课会系统讲重定向。

另外，`docker logs web | tail -n 1` 会先把**全部**日志读出来再丢掉前面的，日志有几个 G 时非常慢；`docker logs --tail 1 web` 是让 Docker 只读最后一行，快得多。

还有一个细节：stdout 和 stderr 是两条独立的管道，**同一瞬间**写进去的两行，在 `docker logs` 里谁先谁后是不保证的。排查问题时看到顺序"不对"，加 `--timestamps` 看时间戳。

### 2.6 `docker exec`：在运行中的容器里执行命令

```bash
docker exec web cat /etc/os-release   # 在 web 容器里执行一条命令，输出回到你的终端
docker exec -it web sh                 # 进入容器的交互式 shell（人工排查用）
```

- `exec` 只能对**正在运行**的容器用。已停止的容器没有进程，自然没法往里塞命令。
- Alpine 系的镜像里没有 bash，只有 `sh`。`docker exec -it web bash` 会报 `executable file not found`，换成 `sh`。
- 同样的规则：**脚本里永远不要写 `-it`。**

当你要在容器里用 shell 特性（变量、`&&`、管道）时，要显式地交给容器里的 sh：

```bash
docker exec web sh -c '. /etc/os-release && echo "$PRETTY_NAME"'
```

- 外层用**单引号**，你 Mac 上的 zsh/bash 就不会展开 `$PRETTY_NAME`，整串原样交给容器里的 `sh -c` 去执行。
- `. /etc/os-release`：读入这个文件里定义的变量（`.` 等同于 `source`）。
- 如果用双引号，`$PRETTY_NAME` 会在你的 Mac 上先被展开成空字符串，容器拿到的就是 `echo ""`。

shellcheck 看到单引号里有 `$` 会提示 SC2016（"单引号里的变量不会展开，你是不是写错了？"）。这里是故意的，所以用 `# shellcheck disable=SC2016` 告诉它"我知道"。**关掉 shellcheck 警告时，必须在旁边写清楚理由**，否则就是在掩盖问题。

### 2.7 `docker inspect`：查容器的一切元数据

`docker inspect web` 会打印一大坨 JSON：状态、退出码、镜像、端口、挂载、环境变量……全在里面。脚本里一般用 `--format` 只取需要的字段（语法是 Go 模板，`.` 代表整个 JSON 的根）：

```bash
docker inspect --format '{{.State.Status}}'   web   # running / exited / created ...
docker inspect --format '{{.State.ExitCode}}' web   # 退出码
docker inspect --format '{{.Config.Image}}'   web   # 用的是哪个镜像
docker port web 80/tcp                              # 容器 80 端口映射到了本机哪里
```

`docker container inspect web` 是只查容器的版本：容器存在就返回 0，不存在返回非 0，很适合在脚本里判断"有没有这个容器"。

### 2.8 `docker wait` 与退出码

```bash
docker wait web   # 阻塞，直到容器退出，然后打印它的退出码
```

退出码是排障的第一线索：

| 退出码 | 含义 |
|---|---|
| 0 | 正常结束 |
| 1、2、3… | 程序自己报错退出（具体含义看程序） |
| 137 | 128 + 9，被 SIGKILL 杀死：通常是**内存超限被 OOM killer 杀了**，或者 `docker kill` / `docker stop` 超时 |
| 143 | 128 + 15，收到 SIGTERM 后正常退出（`docker stop` 的正常结果） |

`docker run --detach` 只告诉你"容器启动了"，**不会告诉你容器里的任务成功没有**。要拿结果，就得 `docker wait` 等它结束，再看退出码和日志。

### 2.9 在脚本里写 docker 命令的生产级习惯

1. 开头 `set -euo pipefail`（Day 2 学过）：任何命令失败立刻停，不带着错误状态继续往下跑。
2. 所有变量引用加双引号：`"$CONTAINER_NAME"`。
3. 用长选项：`--detach`、`--name`、`--publish`。
4. 不写 `-it`。
5. **"删掉旧容器"要先判断存在，而不是 `|| true`：**

   ```bash
   # 推荐：先判断，再删
   if docker container inspect "$NAME" >/dev/null 2>&1; then
     docker rm -f "$NAME" >/dev/null
   fi

   # 能跑但不推荐
   docker rm -f "$NAME" || true
   ```

   `|| true` 的意思是"不管失败原因是什么都当成功"。容器不存在时它确实没问题，但如果失败原因是 Docker 根本没启动、或者没权限，它也会一声不吭地吞掉，错误要到后面某一行才以更莫名其妙的方式冒出来。先判断再删，就只"容忍"你预期的那种情况，其它错误照常让脚本停下。

   `>/dev/null` 是把输出扔进"黑洞"；`>/dev/null 2>&1` 是把正常输出和错误输出都扔掉。判断存在时我们只关心退出码，不需要它打印一大坨 JSON。

---

## 3. 练习

| 文件 | 类型 | 内容 |
|---|---|---|
| `ex1_run.sh` | 基础 · 填空 | 用 `docker run` 起一个后台 nginx：固定 tag、命名、端口映射、可重复运行 |
| `ex2_inspect.sh` | 基础 · 修 bug | 容器体检脚本，4 个 bug：参数校验、写死的名字、脚本里的 `-it`、漏掉 stderr 的日志 |
| `ex3_lifecycle.sh` | 小实战 | 一次性任务容器：后台启动 → 等结束 → 取状态和退出码 → 收集全部日志 → 删除 → 确认无残留 |

做法：打开文件，读顶部注释里的要求，在 `TODO` 处手写代码。每做完一题就跑一次检查：

```bash
bash check.sh 1      # 只检查第 1 题
bash check.sh        # 检查全部
```

做完 ex1 后可以自己在浏览器打开 http://localhost:8080 看看，再试试 `docker logs drill-web`、`docker exec -it drill-web sh`（这里是人在敲，可以用 `-it`）。
`check.sh` 结束时会删掉 `drill-web`、`drill-job`、`drill-check-web` 三个容器，不会动你的其它容器。

全部 ✓ 之前不要打开 `SOLUTION_做完再看.md`。

---

## 4. 常见坑

1. **选项写在了镜像名后面。** `docker run nginx:1.27-alpine --name web` 不会给容器起名，而是把 `--name web` 当成要在容器里执行的命令，结果容器启动就报错退出。选项一律放在镜像名前面。
2. **在脚本里用 `-it`。** 手动跑一切正常，一进 CI / cron 就报 `the input device is not a TTY`。`-it` 只给坐在键盘前的人用。
3. **以为 `docker stop` 就清理干净了。** 停止的容器仍在磁盘上，名字也被占着，再 `docker run --name 同名` 会报 `Conflict. The container name "/xxx" is already in use`。用 `docker ps -a` 才看得到它们，用 `docker rm` 才能删掉。
4. **`docker logs xxx | grep` 搜不到报错。** 报错多半在 stderr，管道只接 stdout。写成 `docker logs xxx 2>&1 | grep ...`。
5. **用 `latest` 或不写 tag。** 今天能跑，下次重新拉镜像时大版本变了就不能跑，而且你很难查出是什么时候变的。永远写死版本号。另外，端口被占用时会报 `port is already allocated` / `address already in use`：用 `docker ps` 看看是不是之前的容器还占着 8080，或者 Mac 上有别的程序在用它。

---

## 5. 做完之后

```bash
git add day03-docker-containers-basics
git commit -m "day03 docker containers basics"
git push
```
