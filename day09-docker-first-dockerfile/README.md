# Day 9/90 · Docker 第 2/15 课 · 第一个 Dockerfile

预计用时：30–45 分钟

## 为什么要学

上一课你用的是别人做好的镜像。工作中，开发把代码交给你，你要把它变成一个能部署的镜像，靠的就是 Dockerfile。
CI 流水线里的 build 步骤、Kubernetes 和 Azure Container Apps 上跑的服务，源头都是它。
线上常见的「镜像构建失败」「容器一启动就退出」，排查时第一个要打开的文件也是它。

## 1. Dockerfile 是什么

Dockerfile 是一份文本「菜谱」，写明镜像怎么一步步做出来。三样东西要分清：

| 东西 | 比喻 | 怎么得到 |
|---|---|---|
| Dockerfile | 菜谱 | 你手写 |
| 镜像 image | 做好并冷冻的成品 | `docker build` |
| 容器 container | 拿出来加热、正在吃的那一份 | `docker run` |

先完整跑一遍。在终端执行：

```bash
mkdir -p ~/docker-demo
cd ~/docker-demo
echo "my first image" > note.txt
```

（`>` 的意思是把左边命令的输出写进右边的文件，Linux 第 4 课详讲。）

用 Zed 在 `~/docker-demo` 里新建一个文件，名字就叫 `Dockerfile`，没有扩展名，D 大写：

```dockerfile
FROM ubuntu:24.04
RUN mkdir /data
COPY note.txt /data/note.txt
CMD ["cat", "/data/note.txt"]
```

逐行解释：

- `FROM ubuntu:24.04`：以 ubuntu 24.04 镜像为起点，后面的改动都叠在它上面。
- `RUN mkdir /data`：**构建时**在镜像里执行命令，结果存进镜像。
- `COPY note.txt /data/note.txt`：把你电脑上的文件复制进镜像。左边是你电脑上的，右边是镜像里的。
- `CMD ["cat", "/data/note.txt"]`：**容器启动时**默认执行的命令。

构建并运行：

```bash
docker build -t demo:1.0 .
docker run --rm demo:1.0
```

输出 `my first image`，你的第一个镜像就做好了。

- `-t demo:1.0`：给镜像起名字，格式是 `名字:版本`。
- 最后的 `.`：**构建上下文**，意思是「把当前目录交给 Docker 去构建」。漏掉这个点会直接报错。
- `--rm`：容器跑完自动删除。

## 2. FROM：选起点，并且固定版本

```dockerfile
FROM nginx:1.30-alpine
```

冒号后面是 tag。不写 tag 等于 `latest`，而 `latest` 指向的内容会变：今天构建正常，下个月同一份 Dockerfile 可能就坏了。工作中一律写明版本。

`alpine` 表示底层用的是很小的 Alpine Linux，镜像体积小。第 9 课会专门比较。

## 3. RUN：构建时执行命令

最常见的用途是装软件。在 ubuntu 镜像里装 curl 的标准写法：

```dockerfile
RUN apt-get update \
    && apt-get install -y --no-install-recommends curl ca-certificates \
    && rm -rf /var/lib/apt/lists/*
```

- `apt-get update`：下载软件列表。基础镜像里没有这份列表，不先更新就会报 `Unable to locate package`。
- 行尾的 `\`：命令没写完，下一行继续。它必须是这一行的最后一个字符，后面不能有空格。
- `&&`：前一条成功才执行下一条，失败就停，整个构建随之失败。
- `-y`：自动回答 yes。构建时没有人能按键盘，不加就会中断。
- `--no-install-recommends`：只装必需的包，不装「推荐」的附加包，镜像更小。
- `rm -rf /var/lib/apt/lists/*`：删掉软件列表，装完就没用了。这条命令只在构建中的镜像里执行，不影响你的 Mac。

**为什么三步要写在同一条 RUN 里？**

1. 每条 RUN 会生成一「层」，层一旦生成就不能再变小。在下一条 RUN 里删文件，上一层里的文件还占着体积。
2. Docker 会缓存每一层。把 `update` 单独写一条，以后改安装列表时，它可能直接用几个月前的旧列表，导致装包失败。缓存的细节下一课讲。

## 4. COPY：把文件放进镜像

```dockerfile
COPY app.conf /etc/app/app.conf
COPY site/ /usr/share/nginx/html/
COPY a.sh b.json ./
```

- 第 1 行：复制一个文件，目标写完整路径。目标目录不存在会自动创建。
- 第 2 行：源是目录时，复制的是目录**里面的内容**，不包括 `site` 这层目录本身。`/usr/share/nginx/html/` 就是 nginx 官方镜像默认读取网页的目录。
- 第 3 行：一次复制多个文件，目标必须以 `/` 结尾。`./` 表示镜像里的当前工作目录。

**源路径永远相对于构建上下文**，也就是 `docker build` 最后那个参数。例如：

```bash
docker build -t day09-ex1 ex1_hello
```

上下文是 `ex1_hello` 目录，所以 Dockerfile 里写 `COPY hello.sh ...`，不要写 `COPY ex1_hello/hello.sh ...`。
上下文以外的文件拿不到，`COPY ../xxx` 会报 `not found`。

## 5. WORKDIR：设置工作目录

```dockerfile
WORKDIR /app
COPY start.sh ./
CMD ["bash", "start.sh"]
```

`WORKDIR /app` 之后，所有指令和容器启动时的当前目录都是 `/app`；目录不存在会自动创建。所以上面的文件会复制到 `/app/start.sh`，CMD 也能用相对路径找到它。

不要用 `RUN cd /app` 代替：每条 RUN 都在新的 shell 里执行，`cd` 的效果到这条 RUN 结束就没了。

## 6. CMD：容器启动时执行什么

```dockerfile
CMD ["nginx", "-g", "daemon off;"]
```

- 这是 JSON 数组写法：方括号，每个词单独一对**双引号**，逗号隔开。命令行里用空格分开的每一段就是一个元素。
- 用单引号就不是合法的 JSON，Docker 会把整行当成普通 shell 命令，启动时报 `[nginx,: not found`，然后退出。
- 一个 Dockerfile 里只有**最后一条** CMD 生效。
- 不写 CMD，就沿用基础镜像自带的。ubuntu 自带的是 `bash`。
- `docker run` 时可以临时换掉它：`docker run --rm demo:1.0 ls /data` 执行的是 `ls /data`。这是排查镜像内容最方便的办法。

**容器的寿命等于主进程的寿命。** CMD 启动的进程一结束，容器就停。`daemon off;` 让 nginx 留在前台运行，否则它转到后台，主进程结束，容器马上退出。

### RUN 和 CMD 的区别（面试必问）

| | RUN | CMD |
|---|---|---|
| 什么时候执行 | `docker build` 时 | `docker run` 时 |
| 结果 | 存进镜像 | 不改变镜像 |
| 能写几条 | 多条，每条都执行 | 只有最后一条生效 |
| 典型用途 | 装软件、建目录、生成文件 | 启动服务 |

判断方法：这件事做一次就够，用 RUN；每次启动都要做，用 CMD。

## 7. 在脚本里判断 docker 命令是否成功

`docker run` 会把容器里主进程的退出码原样返回，所以可以直接放进 `if`（Shell 第 2 课的内容）：

```bash
if docker run --rm demo:1.0 ls /data; then
  echo "目录存在"
else
  echo "目录不存在" >&2
  exit 1
fi
```

- `if` 后面直接跟命令：退出码是 0 走 `then`，其他走 `else`。
- `>&2`：把这句话打印到标准错误，报错信息都应该走这里。
- `exit 1`：告诉调用者「我失败了」。漏掉它，CI 会以为一切正常。

## 8. 出错了怎么查

- **构建失败**：报错里有 `>>>` 标出是 Dockerfile 的哪一行，再往上几行就是真正的原因。
- **构建成功，内容不对**：`docker run --rm 镜像名 ls -l /某目录`，看文件在不在。
- **容器启动就退出**：`docker ps -a` 找到它，再 `docker logs 容器名`。
- **想知道镜像的 CMD 是什么**：`docker image inspect --format '{{json .Config.Cmd}}' 镜像名`

## 练习

| 文件 | 类型 | 内容 |
|---|---|---|
| `ex1_hello/Dockerfile` | 填空 | 用 FROM / RUN / COPY / CMD 各写一行 |
| `ex2_website/Dockerfile` | 改错 | nginx 网站镜像，4 处错误，位置都标好了 |
| `ex3_report/Dockerfile` 和 `ex3_report/build_and_run.sh` | 小实战 | 做一个自带 jq 的工具镜像，再写一键构建运行脚本，共约 15 行 |

`hello.sh`、`report.sh`、`services.json`、`site/index.html` 都已写好，不用改。

在 `day09-docker-first-dockerfile` 目录下检查：

```bash
bash check.sh      # 全部
bash check.sh 1    # 只查第 1 题
```

装了 hadolint、shellcheck 的话，通过后可能还会看到几条「建议」，只供参考，不影响通过。

## 常见坑

1. **漏了 `docker build` 最后的 `.`**。那是构建上下文，不是句号。
2. **用 RUN 启动服务**。`RUN nginx -g "daemon off;"` 会让构建一直卡住。真卡住了就按 Ctrl+C。
3. **CMD 用了单引号**。只有双引号才是合法的 JSON。
4. **改了 Dockerfile 或源文件，却没有重新 build**。镜像不会自己更新，每次改完都要先 build 再 run。
5. **COPY 的源路径写成相对于终端当前目录**。它只相对于构建上下文。

## 做完以后

清理今天的演示镜像（可选，没建过的会提示 No such image，不用管）：

```bash
docker image rm demo:1.0 day09-ex1 day09-ex2 day09-report:1.0
```

回到仓库根目录提交：

```bash
git add day09-docker-first-dockerfile
git commit -m "day09 第一个 Dockerfile"
git push
```
