# Day 9 参考答案

先自己做，卡住超过 15 分钟再看对应的那一题。看完合上，自己重新写一遍。

## 练习 1

```dockerfile
FROM ubuntu:24.04
RUN mkdir -p /app/logs
COPY hello.sh /app/hello.sh
CMD ["bash", "/app/hello.sh"]
```

- `mkdir -p`：连父目录 `/app` 一起创建。不加 `-p` 时 `/app` 不存在，构建会失败。
- `CMD` 用 `bash 脚本` 的形式启动，所以 hello.sh 有没有可执行权限都不影响。

能跑但不规范的写法：

- `CMD bash /app/hello.sh`（shell 形式）：输出一样，但 Docker 会在外面多包一层 `/bin/sh -c`。对长期运行的服务来说，`docker stop` 的停止信号可能传不到你的程序，只能等超时后被强杀。**check.sh 会判失败**。第 5 课细讲。
- `FROM ubuntu`：等于 `ubuntu:latest`，版本会漂移。**check.sh 会判失败**。

## 练习 2

```dockerfile
FROM nginx:1.30-alpine
COPY site/ /usr/share/nginx/html/
RUN echo "version=1.0" > /usr/share/nginx/html/version.txt
CMD ["nginx", "-g", "daemon off;"]
```

1. 固定 tag，保证每次构建的起点一致。
2. nginx 官方镜像默认从 `/usr/share/nginx/html/` 读网页。`/var/www/html/` 是 Debian/Ubuntu 用 apt 装的 nginx 的默认目录，两者容易混。
3. 版本文件构建时生成一次就够，用 RUN。原来写成 CMD，又被后面那条 CMD 覆盖，所以从来没有执行过。
4. JSON 只认双引号。原来的写法被当成 shell 命令，报 `[nginx,: not found`，退出码 127。

能跑但要知道代价的写法：

- 删掉最后一条 CMD：能跑，**check.sh 也会通过**，因为基础镜像自带同样的 CMD。真实项目里两种都常见；写出来的好处是，看文件的人不用去查基础镜像。
- `FROM nginx:alpine`：能跑，但这个 tag 会随新版本移动，和 latest 是同一类问题。**check.sh 会判失败**。

## 练习 3

`ex3_report/Dockerfile`：

```dockerfile
FROM ubuntu:24.04

RUN apt-get update \
    && apt-get install -y --no-install-recommends jq \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY report.sh services.json ./

CMD ["bash", "report.sh"]
```

`ex3_report/build_and_run.sh`：

```bash
#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

IMAGE="day09-report:1.0"

docker build -t "$IMAGE" .

if docker run --rm "$IMAGE"; then
  echo "运行成功"
else
  echo "运行失败" >&2
  exit 1
fi
```

为什么这样写：

- 装软件放在 COPY 前面：软件很少变，脚本和数据常变。这个顺序让改脚本后的重新构建更快，下一课专门讲。
- `docker build` 没有放进 `if`：开头有 `set -e`，构建失败脚本会直接停下，不会继续运行旧镜像。
- `docker run` 放进 `if`：在 `if` 条件里的命令失败不会触发 `set -e`，所以能走到 else，打印自己的错误信息。
- `"$IMAGE"` 加双引号，是 Shell 第 1 课定下的习惯。

能跑但不规范的写法：

- 把 `apt-get update` 和 `install` 拆成两条 RUN：第一次能成功，以后改安装列表时可能用到缓存里的旧列表。**check.sh 会判失败**。
- 另起一条 RUN 清理列表：文件看起来没了，但上一层还占着体积，等于没清。**check.sh 会判失败**。
- `COPY . ./`：能跑，**check.sh 也会通过**，但会把 Dockerfile、build_and_run.sh 等无关文件一起带进镜像；真实项目里还可能带进密钥。第 4 课讲怎么用 .dockerignore 控制。
- 用 `chmod +x` 加 `CMD ["./report.sh"]`：这是正规写法，工作中也常见，只是本题要求用 bash 运行，所以 **check.sh 会判失败**。

生产环境还差什么：这个镜像默认用 root 运行，第 7 课会改成普通用户。

## 面试题

### 1. RUN 和 CMD 有什么区别？

RUN 在 `docker build` 时执行，结果存进镜像，可以写多条，用来装软件、准备文件。
CMD 在容器启动时执行，指定默认命令，只有最后一条生效，而且可以被 `docker run 镜像 其他命令` 覆盖。

加分点：举一个用错的后果。用 RUN 启动 nginx，构建会卡住；用 CMD 装软件，每次启动都要重装，而且会占掉启动服务的那条 CMD。

### 2. 为什么 `apt-get update` 和 `apt-get install` 要写在同一条 RUN 里？

两个原因：

1. **缓存**。Docker 按层缓存。`update` 单独成一层时，它的文字没变就会直接用缓存。以后往 `install` 里加新包，用的还是旧软件列表，可能找不到包，或者装到旧版本。
2. **体积**。写在一起，才能在同一层里把 `/var/lib/apt/lists/*` 删掉。层是只增不减的，在后面的层删除，前面那层的体积不变。

加分点：主动提到 `--no-install-recommends`，说明它能减少不必要的包，也减少漏洞扫描时报出来的项。
