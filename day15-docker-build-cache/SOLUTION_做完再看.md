# Day 15 参考答案 —— 做完再看

> 自己跑通 `./check.sh` 之前别看。卡住超过 15 分钟，先看对应题的「思路」，别直接抄代码。

---

## 练习 1：ex1-merge-run/Dockerfile

```dockerfile
FROM alpine:3.22

RUN apk add --no-cache curl

RUN dd if=/dev/urandom of=/tmp/installer.bin bs=1M count=30 \
    && mkdir -p /opt/tool \
    && rm /tmp/installer.bin

CMD ["curl", "--version"]
```

**为什么这样写**

- `apk add --no-cache curl`：一条搞定，临时拉最新索引、装完不留。没有过期索引的风险，镜像也小。
- 三条合一：下载、安装、删除都在同一层里发生，这一层最终只剩 `/opt/tool` 这个空目录。`docker history` 里那一行会是几 kB 甚至 0B，而不是 30MB。
- 用 `&&` 而不是 `;`：`;` 是「不管前面成没成功都继续」，前一步失败了还会往下跑，最后构建可能「成功」但镜像是坏的。`&&` 保证任何一步失败整条 RUN 失败。

**能跑但不规范的写法（都会被 check.sh 判失败）**

| 写法 | 代价 | check.sh |
|---|---|---|
| `RUN apk update && apk add curl` | 索引留在镜像里（约 2–3MB 白占）；而且多余 | ✗（检查到 apk update） |
| `RUN apk add curl`（不带 --no-cache） | 同上，索引缓存留在 /var/cache/apk | ✗ |
| dd、mkdir、rm 分三条 RUN | 镜像永远多背 30MB | ✗（history 里有 ≥10MB 的层） |
| 合并后还留着单独的 `RUN rm /tmp/installer.bin` | 文件已经被删了，rm 报错，构建直接失败 | ✗（build 失败） |

---

## 练习 2：ex2-fix-order/Dockerfile

```dockerfile
FROM golang:1.25-alpine
WORKDIR /src

# 系统包：几个月不变 → 最先装
RUN apk add --no-cache git

# 依赖清单 + 下载依赖：只有加/升级依赖时才变
COPY go.mod ./
RUN go mod download

# 源码：每次提交都变 → 放最后
COPY . .
RUN go build -o /usr/local/bin/greet .

CMD ["greet"]
```

**三处错误分别怎么改**

1. **错误 1（层顺序）**：`COPY . .` 拆成两步 —— 先 `COPY go.mod ./`，`go mod download` 之后再 `COPY . .`。这样改源码时，依赖下载那一步能走缓存。真实项目里写 `COPY go.mod go.sum ./`。
2. **错误 2（缓存陷阱）**：`RUN apk update` 直接删掉。`--no-cache` 已经会拉最新索引。
3. **错误 3（层顺序）**：`apk add git` 挪到所有 COPY 之前。它跟源码毫无关系，没理由被源码改动拖着重跑。另外它必须在 `go mod download` 之前，因为真实项目里下载依赖要用 git。

**关于最后一条用 `COPY . .` 还是 `COPY *.go ./`**：两种都能过检查。`COPY . .` 会把 Dockerfile 自己也复制进去，改 Dockerfile 的注释也会让这一层失效；这个问题下一课（第 4 课 `.dockerignore`）专门解决。

**一个能骗过「顺序检查」但骗不过「缓存实验」的写法**：`COPY go.mod main.go ./` 放第一条。顺序看着对，但 main.go 混进了依赖层，改代码照样重下依赖 —— check.sh 的缓存实验会判 ✗。

---

## 练习 3：ex3-web-layers/Dockerfile

```dockerfile
# 基础镜像：升级 Go 版本时才变
FROM golang:1.25-alpine
WORKDIR /src

# 依赖清单：加/升级依赖时才变
COPY go.mod ./
RUN go mod download

# Go 源码：每次改后端都变
COPY *.go ./
RUN go build -o /usr/local/bin/web .

# 静态网页：变得最勤，而且跟编译无关 → 排在编译之后
COPY public/ /srv/public/

CMD ["web"]
```

**为什么 public/ 要放在 go build 之后**

如果写成 `COPY *.go ./` + `COPY public/ /srv/public/` + `RUN go build`，或者干脆 `COPY . .` 再编译，那么前端同事改一个字的 HTML，`go build` 的父层就变了 → 重新编译。今天这个小程序编译只要几秒，但真实服务编译几分钟很常见，一天改几十次网页，整个团队的时间就这么没了。

把 public 放在编译**之后**：改网页时，从 `COPY public/` 这一步才开始失效，它后面只剩一个 `CMD`（元数据，零成本）。改 Go 代码时，从 `COPY *.go` 开始失效，go build 重跑（应该的），后面的 `COPY public/` 也跟着重跑，但那只是复制几个文件，毫秒级。

**会被判 ✗ 的写法**

| 写法 | 问题 | check.sh |
|---|---|---|
| `COPY . .` | 题目禁止；任何改动都会重编译 | ✗ 静态检查 |
| public 放在 go build 之前 | 改网页触发重编译 | ✗ 缓存实验 A |
| `COPY public /srv/` | 网页落在 /srv/index.html，程序找 /srv/public/ | ✗ 首页没有 "Day 15" |
| `CMD web`（shell 形式） | 能跑，但进程不是 PID 1，收不到 `docker stop` 的信号，要等 10 秒被强杀（第 5 课详讲） | ✗ 题目要求 exec 形式 |

---

## 面试题

### Q1：Docker 构建缓存是怎么工作的？为什么要先 COPY 依赖文件、再 COPY 源码？

**参考回答：**

Docker 镜像由一层层只读层组成，`RUN`、`COPY`、`ADD` 各产生一层。构建时 Docker 从上往下逐条检查：父层相同、指令相同，就复用之前的结果；对 `COPY`/`ADD` 还会比较被复制文件的内容校验和；对 `RUN` 只比较指令文字，不看执行结果。

关键是**一层失效，后面所有层都要重建**，因为它们的父层变了。所以要按变化频率从低到高排：系统包 → 依赖清单和依赖下载 → 源码和编译 → 最常变的静态资源。先只 COPY `go.mod`/`package.json` 这类依赖清单并安装依赖，源码改动就不会让依赖下载重跑，构建能从几分钟降到几秒。

（加分点：提到 `--progress=plain` 看 CACHED、`docker history` 看层、`.dockerignore` 防止无关文件让 `COPY . .` 失效、CI 里要配置构建缓存否则每次都是冷构建。）

### Q2：为什么 `apt-get update` 要和 `apt-get install` 写在同一个 RUN 里？在后面单独写一个 `RUN rm` 删掉大文件能减小镜像吗？

**参考回答：**

`RUN` 的缓存只看指令文字。如果 `apt-get update` 单独一行，它的结果会被缓存；以后改了 `install` 那行加新包，`update` 那层仍然命中缓存，用的是很久以前的软件包索引，可能装到旧版本甚至报找不到包。写在同一个 RUN 里，任何包列表的变化都会让 update 一起重跑，索引永远是新的。标准写法是 `apt-get update && apt-get install -y --no-install-recommends ... && rm -rf /var/lib/apt/lists/*`，Alpine 上等价于 `apk add --no-cache ...`。

后面单独 `RUN rm` **不能**减小镜像。层是叠加的，后一层删除文件只是加一个「隐藏」标记，原文件的数据还留在前一层里，镜像总大小不变。必须在产生文件的同一条 RUN 里用 `&&` 把它删掉；或者用多阶段构建，只把最终产物复制到干净的镜像里（第 8 课讲）。
