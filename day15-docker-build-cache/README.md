# Day 15/90 · Docker 第 3/15 课 · 构建缓存与层顺序

预计用时：30–45 分钟（第一次跑 check.sh 要拉 golang:1.25-alpine，约 250MB，网速慢就多等几分钟）

---

## 1. 为什么要学

你在公司接手一个 Go 服务，CI 里每次 `docker build` 要 6 分钟，开发改一行 HTML 也要等 6 分钟才能部署。你打开 Dockerfile，第三行就是 `COPY . .`，后面跟着装系统包、下载依赖、编译。只要把几条指令**换个顺序**，同样的构建就能降到 20 秒。

这是 DevOps 岗位上最常见、见效最快的优化之一，面试里「怎么优化 Dockerfile / 怎么加速构建」几乎必问。今天学的就是它背后的原理：**镜像是一层一层叠起来的，Docker 会复用没变的层，而一层一变，后面全部重来。**

---

## 2. 知识点详解

### 2.1 复习：WORKDIR

```dockerfile
WORKDIR /src
```

- 设置「后面所有指令的当前目录」。目录不存在会自动创建。
- 之后 `COPY go.mod ./` 里的 `./` 就是 `/src/`，`RUN go build` 也在 `/src` 里执行。
- 别用 `RUN cd /src` —— 每条 RUN 是独立的 shell，`cd` 出了这一行就失效了。

### 2.2 镜像 = 一叠只读的层

```dockerfile
FROM golang:1.25-alpine          # 第 0 层：基础镜像（本身也是好几层）
WORKDIR /src                     # 元数据（几乎不占空间）
COPY go.mod ./                   # 新的一层：多了 /src/go.mod
RUN go mod download              # 新的一层：多了下载下来的依赖
COPY . .                         # 新的一层：多了全部源码
RUN go build -o /usr/local/bin/app .   # 新的一层：多了编译好的程序
CMD ["app"]                      # 元数据：只是记录「启动时跑什么」
```

逐行理解：

- **`RUN`、`COPY`、`ADD` 会产生真正装文件的层**。每一层只记录「相对于下面那层，多了/改了/删了哪些文件」。
- `WORKDIR`、`CMD`、`ENV` 这类只改「设置」，不装文件。
- 最终镜像 = 把这些层从下往上叠起来。

亲眼看看：

```bash
docker history golang:1.25-alpine
```

每一行是一层，`SIZE` 是这一层增加的大小，`CREATED BY` 是产生这一层的指令。

### 2.3 构建缓存：Docker 怎么决定「这一步要不要重跑」

`docker build` 从上往下一条一条处理指令。每到一条，它问：**「我以前有没有在『同一个父层』上执行过『同一条指令』？」** 有，就直接拿旧结果（显示 `CACHED`），不重跑。

判定规则（记住这三条就够了）：

| 指令 | 什么时候算「没变」，可以用缓存 |
|---|---|
| `RUN` | 父层一样 + **指令文字一模一样**。Docker 不会去看命令的执行结果有没有变 |
| `COPY` / `ADD` | 父层一样 + 指令一样 + **被复制的文件内容一样**（按内容算校验和，不看修改时间） |
| 其他（`WORKDIR`、`CMD`…） | 父层一样 + 指令一样 |

动手看缓存（用今天练习 2 的目录就行，改完之后）：

```bash
docker build --progress=plain -t demo ex2-fix-order
```

- `--progress=plain`：把构建过程完整打印出来，不折叠。
- 第二次跑同样的命令，你会看到这种输出：

```
#7 [3/7] RUN apk add --no-cache git
#7 CACHED
#8 [4/7] COPY go.mod ./
#8 CACHED
```

`#7` 是步骤编号，`[3/7]` 是「第 3 步，共 7 步」，下一行 `#7 CACHED` 就是「这一步用了缓存」。没有 `CACHED` 的步骤就是真的重跑了。check.sh 就是靠读这几行来判断你的层顺序对不对。

### 2.4 一步失效，后面全部失效（今天最重要的一句话）

缓存判定里有个「父层一样」。一旦某一步没命中缓存，它产出的是一个**新的**层，那后面所有指令的「父层」都变了 —— **后面每一步都要重跑，不管它们自己变没变。**

```dockerfile
# ❌ 错误顺序
FROM golang:1.25-alpine
WORKDIR /src
COPY . .                 # 改了 main.go 的一个字 → 这一层变了
RUN go mod download      # 父层变了 → 重跑（其实依赖根本没变，白下）
RUN go build -o /usr/local/bin/app .   # 重跑
```

```dockerfile
# ✅ 正确顺序
FROM golang:1.25-alpine
WORKDIR /src
COPY go.mod ./           # 只复制依赖清单。改 main.go 不影响这一层 → CACHED
RUN go mod download      # 父层没变、指令没变 → CACHED（省下最慢的一步）
COPY . .                 # main.go 变了 → 从这里开始重跑
RUN go build -o /usr/local/bin/app .   # 重跑（这是应该的，源码变了必须重编译）
```

### 2.5 层顺序原则：按「变化频率」从少到多排

把 Dockerfile 想成一叠盘子，**越往下的越不该动**：

1. 基础镜像、系统包（几个月变一次）
2. 依赖清单 + 下载依赖（加/升级依赖时才变，几周一次）
3. 源码 + 编译（每次提交都变）
4. 和编译无关、但变得最勤的东西，比如静态网页、配置模板（一天好几次）

其他语言同一个套路，只是「依赖清单」的文件名不同：

| 语言 | 先复制 | 再执行 |
|---|---|---|
| Go | `go.mod go.sum` | `go mod download` |
| Node.js | `package.json package-lock.json` | `npm ci` |
| Rust | `Cargo.toml Cargo.lock` | 需要一点技巧，第 8 课多阶段构建再说 |

> 今天的小程序没有第三方依赖，所以**没有 go.sum**，练习里只写 `COPY go.mod ./`。真实项目要写 `COPY go.mod go.sum ./`。

### 2.6 RUN 的缓存陷阱：`apk update` / `apt-get update` 不能单独一行

RUN 的缓存只看**指令文字**。所以：

```dockerfile
# ❌
RUN apk update            # 第一次构建时拉的软件包索引，被缓存成一层
RUN apk add curl          # 三个月后加了一个包改成 apk add curl git：
                          # 上面那行文字没变 → 还用三个月前的旧索引 → 装到旧版本，甚至报找不到包
```

Alpine 的正确写法只有一行：

```dockerfile
# ✅
RUN apk add --no-cache curl
```

- `apk add`：安装软件包。
- `--no-cache`：**临时**拉取最新索引来安装，装完不把索引留在镜像里。所以既不会用到过期索引，镜像也更小，`apk update` 完全不需要。

Debian/Ubuntu 基础镜像对应的写法（今天不练，但面试常问，见到要认识）：

```dockerfile
RUN apt-get update \
    && apt-get install -y --no-install-recommends curl \
    && rm -rf /var/lib/apt/lists/*
```

`update` 和 `install` **必须写在同一条 RUN 里**，理由和上面一样；最后的 `rm` 是删掉索引给镜像瘦身。

### 2.7 删文件必须在同一个 RUN 里：层只能加，不能减

每层只记录「相对下面一层的变化」。在**后面一层**里删文件，只是加了一个「这个文件看不见了」的标记，**前面那层里的数据还在镜像里**，镜像一个字节都没变小。

```dockerfile
# ❌ 镜像里永远背着 30MB
RUN dd if=/dev/urandom of=/tmp/installer.bin bs=1M count=30   # 这一层 +30MB
RUN rm /tmp/installer.bin                                      # 这一层 +0，只是「藏起来」

# ✅ 下载、使用、删除在同一层里完成，这一层最终 ≈ 0
RUN dd if=/dev/urandom of=/tmp/installer.bin bs=1M count=30 \
    && mkdir -p /opt/tool \
    && rm /tmp/installer.bin
```

逐个解释：

- `dd if=/dev/urandom of=... bs=1M count=30`：生成一个 30MB 的随机文件，**今天只用来模拟「下载安装包」，照抄即可**。
- `&&`（Shell 第 2 课讲过）：前一个命令成功（退出码 0）才执行下一个。任何一步失败，整条 RUN 失败，构建停下 —— 这正是我们要的。
- `\`：行尾的反斜杠表示「这一行没完，下一行接着」。纯粹为了好读。**`\` 后面不能有空格**，否则就不算续行了。
- `mkdir -p /opt/tool`：模拟「安装」。

验证：

```bash
docker history <镜像名>
```

看 `CREATED BY` 里带 `installer.bin` 的那一行，`SIZE` 是 30MB 左右就说明没删掉，几 kB 或 0B 才对。

### 2.8 COPY 的两个细节（练习 3 要用）

**① 一次复制多个文件：通配符 + 目标以 `/` 结尾**

```dockerfile
COPY *.go ./
```

- `*.go`：构建目录里所有 `.go` 结尾的文件（今天是 main.go 和 handlers.go）。
- `./`：复制到当前目录（WORKDIR）。官方规定：**源文件有多个时，目标必须是目录且以 `/` 结尾**。新版构建器对 `.` 也宽容，但养成写 `/` 的习惯。

**② 复制目录：复制的是「目录里面的内容」，不是目录本身**

```dockerfile
COPY public/ /srv/public/
```

- 结果：`public/index.html` → `/srv/public/index.html`。✅
- 如果写成 `COPY public /srv/`，结果是 `/srv/index.html`，**不会**出现 `/srv/public/` 这一级 —— 这一点和 Linux 的 `cp -r` 不一样，很多人踩过。

### 2.9 两个常用的缓存相关命令

```bash
docker build --no-cache -t demo .   # 完全不用缓存，从头构建（怀疑缓存有问题时用）
docker builder prune                # 清理构建缓存，腾磁盘空间（会让下次构建变慢）
```

更高级的（今天只认识名字，不练）：`RUN --mount=type=cache` 可以让 go/npm 的下载缓存跨构建保留；CI 里的缓存放在 CI/CD 第 6 课讲。

---

## 3. 练习（3 道）

| 题 | 文件 | 类型 | 要你做什么 |
|---|---|---|---|
| 1 | `ex1-merge-run/Dockerfile` | 填空 | 写一条 `apk add --no-cache`；把 3 条 RUN 合成 1 条 |
| 2 | `ex2-fix-order/Dockerfile` | 改错（3 处，已标位置和类型） | 改顺序，删掉陷阱行 |
| 3 | `ex3-web-layers/Dockerfile` | 骨架 + 手写约 10–15 行 | 给 Go Web 服务写 Dockerfile，让「改网页不重编译、改代码不重下依赖」 |

题目要求全在文件注释里。**只改 Dockerfile，别动 .go / .html / go.mod 文件。**

运行检查：

```bash
cd day15-docker-build-cache
chmod +x check.sh        # 第一次需要
./check.sh               # 全部检查
./check.sh 3             # 只检查第 3 题
```

check.sh 会在临时目录里复制你的练习、改文件、连续 build 好几次，看哪些步骤是 `CACHED`。它**不会**改动你的文件。整套跑一次大约 1–2 分钟。

想自己观察（推荐做完练习 3 后试一次）：

```bash
cd ex3-web-layers
docker build --progress=plain -t web-demo .    # 第一次
```

然后用 Zed 打开 `public/index.html`，在 `<p>` 里随便加一个字、保存，再跑一次同样的 build 命令，找 `RUN go build` 那一步，下一行应该是 `CACHED`。看完把那个字删掉、保存。

---

## 4. 常见坑

1. **`COPY . .` 放在最前面。** 能跑，但任何文件改一个字，后面所有步骤全部重来。先复制依赖清单，下载完依赖再复制源码。
2. **`apk update` / `apt-get update` 单独一行。** 被缓存成过期索引。Alpine 用 `apk add --no-cache`；Debian/Ubuntu 把 `update && install && rm -rf /var/lib/apt/lists/*` 写在同一条 RUN。
3. **以为后面一条 `RUN rm` 能让镜像变小。** 不能。下载、使用、删除必须在同一条 RUN 里用 `&&` 串起来。合并之后记得把原来那条单独的 `RUN rm` 删掉，否则文件已经没了，`rm` 会报错让构建失败。
4. **`COPY public /srv/` 以为会得到 `/srv/public/`。** 不会，复制的是目录里的内容。要写 `COPY public/ /srv/public/`。
5. **hadolint 会对 `apk add --no-cache curl` 报 DL3018（没固定软件包版本）。** 这是第 15 课（镜像安全）的内容，今天的 check.sh 不跑 hadolint，你自己手动跑看到这条警告不用管。

---

做完：

```bash
git add day15-docker-build-cache
git commit -m "day15 docker build cache"
git push
```
