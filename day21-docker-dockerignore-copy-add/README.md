# Day 21/90 · Docker 第 4/15 课 · .dockerignore、COPY vs ADD

预计用时：30–45 分钟

> 本课的写法约定（Day 20 你提过分不清占位符）：
> **`<尖括号里的中文>` = 占位符，要换成你自己的内容；除此之外的字符全部原样照写。**
> 例：`COPY <源路径> <目标路径>` → 实际写成 `COPY default.conf /etc/nginx/conf.d/default.conf`

---

## 1. 为什么要学

真实事故：某团队的静态站 Dockerfile 只有一句 `COPY . /usr/share/nginx/html/`，没写 `.dockerignore`。上线后有人访问 `https://站点/.env`，直接拿到了数据库密码；访问 `/.git/config` 还能把整个代码历史下载回去。这类问题在安全扫描里是高危项（你在 Defender for Cloud 里天天看的那类 recommendation，到了容器这层就是它）。

另一个日常场景：`docker build` 每次都要等几十秒「transferring context」，因为 `node_modules`、`target/`、几百 MB 的日志全被发给了 Docker。写好 `.dockerignore` 之后变成 1 秒。

COPY 和 ADD 的区别是 Docker 面试的固定考题，hadolint（CI 里常跑的 Dockerfile 检查器）也会直接拦下用错的 ADD。

---

## 2. 知识点详解

### 2.1 什么是「构建上下文」（build context）

```bash
docker build -t myapp .
```

逐个解释：

- `docker build`：构建镜像。
- `-t myapp`：给镜像起名叫 myapp。
- `.`：**这个点就是构建上下文**——当前目录。Docker 会把这个目录（连同所有子目录）打包，整个发给 Docker 引擎。

关键点：**Dockerfile 里的 COPY/ADD 只能从构建上下文里取文件。** 上下文之外的文件（比如上一级目录）Dockerfile 根本拿不到。

你可以在构建输出里看到上下文有多大：

```
=> [internal] load build context
=> => transferring context: 2.31kB
```

`2.31kB` 就是这次发给 Docker 的上下文大小。如果你看到几百 MB，说明有不该发的东西被发过去了。

### 2.2 不写 .dockerignore 的三个代价

1. **慢**：大文件每次构建都要传一遍。
2. **缓存失效**（接 Docker 第 3 课）：`COPY . .` 这一层的缓存是看「复制进去的文件有没有变」。`.git` 目录每次 commit 都会变、日志文件每分钟都在变——它们一进上下文，`COPY . .` 和后面所有层的缓存就全废了，每次都从这里重新构建。
3. **泄密**：`.env`、密钥文件被 COPY 进镜像。镜像推到仓库后，任何能拉镜像的人都能把它们翻出来。

### 2.3 .dockerignore 语法

`.dockerignore` 是一个纯文本文件，**放在构建上下文的根目录**（也就是 `docker build` 最后那个 `.` 指的目录）。文件名以点开头，是隐藏文件：macOS 的 Finder 默认看不见，终端里用 `ls -a` 才能看到。

最小例子：

```
# 这是注释
.git
.env
*.log
**/*.log
build
!build/keep.txt
```

逐行解释：

| 行 | 意思 |
|---|---|
| `# 这是注释` | `#` 开头的行是注释，没有作用 |
| `.git` | 排除根目录下名叫 `.git` 的东西（目录就整个目录都排除） |
| `.env` | 排除根目录下的 `.env` 文件 |
| `*.log` | `*` 匹配任意字符。**只匹配根目录**的 `xxx.log`，比如 `debug.log`；`logs/app.log` 匹配不到 |
| `**/*.log` | `**` 匹配「任意多层目录，包括 0 层」。所以 `debug.log`、`logs/app.log`、`a/b/c/x.log` 全部匹配 |
| `build` | 排除整个 build 目录 |
| `!build/keep.txt` | `!` 开头 = 例外，把这个文件「放回来」 |

三条最重要的规则：

- **路径都相对于上下文根目录**。写 `secret.txt` 只排除根目录的那个，不会排除 `sub/secret.txt`。
- **从上往下读，后面的规则覆盖前面的。** 所以 `!` 例外必须写在它要「救回来」的那条排除规则**下面**。写反了，例外会被后面的排除规则盖掉。
- 目录末尾的 `/` 写不写都一样：`build` 和 `build/` 效果相同。

**白名单写法**（生产中很常用）：先排除一切，再把需要的放回来。

```
*
!go.mod
!go.sum
!main.go
```

- `*`：排除所有东西。
- 后面三行：只把构建需要的 3 个文件放回来。

好处：以后有人往目录里丢了新的密钥、日志、大文件，默认就不会进上下文。代价：新增了真正需要的文件时，要记得加一行 `!`。

> 你不用把 `Dockerfile` 放回白名单：Docker 读取 Dockerfile 走的是单独的通道，即使它被排除，构建照样能进行（只是 `COPY .` 时不会把它复制进镜像）。

### 2.4 自查技巧：看看上下文里到底有什么

写完 `.dockerignore`，怎么确认它生效了？用一个「只负责列文件」的临时 Dockerfile。

第 1 步，在**项目目录之外**建一个文件 `/tmp/ctx.Dockerfile`，内容两行：

```dockerfile
FROM alpine:3.20
COPY . /ctx
```

- `FROM alpine:3.20`：用一个很小的 Linux 镜像。
- `COPY . /ctx`：把整个构建上下文（已经过 `.dockerignore` 过滤）复制到镜像的 `/ctx`。

第 2 步，在项目目录里运行：

```bash
docker build -f /tmp/ctx.Dockerfile -t ctx-check .
docker run --rm ctx-check find /ctx -type f
docker image rm ctx-check
```

- `-f /tmp/ctx.Dockerfile`：`-f` 指定用哪个 Dockerfile；**上下文仍然是最后的 `.`**，`.dockerignore` 也仍然从 `.` 里读。
- `find /ctx -type f`：列出所有文件（Linux 第 2 课学过）。
- 列出来的就是「真正发给 Docker 的文件」。不该出现的出现了，就去改 `.dockerignore`。
- 最后一行删掉这个临时镜像。

`check.sh` 就是用这个办法检查你的 `.dockerignore` 的。

### 2.5 COPY 详解

基本形式：

```dockerfile
COPY <源路径> <目标路径>
```

- 源路径：相对于**构建上下文**。
- 目标路径：镜像里的路径。如果写相对路径（如 `./`），就相对于 `WORKDIR`。

下面每个例子都假设前面有 `WORKDIR /app`。

**规则 1：复制单个文件**

```dockerfile
COPY config.yaml ./
```

结果：`/app/config.yaml`。目标以 `/` 结尾，表示「放进这个目录里」，文件名不变。

```dockerfile
COPY config.yaml /etc/myapp/app.yaml
```

结果：`/etc/myapp/app.yaml`。目标不以 `/` 结尾，表示「复制成这个文件名」（顺便改了名）。目录 `/etc/myapp` 不存在会自动创建。

**规则 2：复制目录 = 只复制目录里的「内容」，不复制目录本身**（最常踩的坑）

假设上下文里有 `static/index.html`：

```dockerfile
COPY static ./
```

结果是 **`/app/index.html`**，不是 `/app/static/index.html`！static 这一层目录「消失」了。想保留目录名，要在目标里写出来：

```dockerfile
COPY static/ ./static/
```

结果：`/app/static/index.html`。

**规则 3：目标不以 `/` 结尾时，会被当成「文件名」**

```dockerfile
COPY a.txt ./docs
```

如果镜像里原本没有 `/app/docs` 目录，结果是：`/app/docs` 是一个**普通文件**（内容就是 a.txt），不是目录。

多个源文件时更危险：

```dockerfile
COPY a.txt b.txt ./docs
```

Docker 官方文档规定：多个源时目标**必须**以 `/` 结尾。但实测较新版本的 Docker 并不报错，而是悄悄生成一个叫 `docs` 的**文件**，内容是最后一个源文件 b.txt，a.txt 被覆盖丢掉了——构建「成功」，结果是错的。hadolint 会报 `DL3021`。正确写法：

```dockerfile
COPY a.txt b.txt ./docs/
```

结论：**目标是目录时，永远以 `/` 结尾。** 养成习惯，就不会踩这个坑。

**规则 4：源路径不能跑出上下文**

```dockerfile
COPY ../shared/banner.txt ./
```

`../` 不会让你拿到上下文外面的文件：Docker 会把它悄悄当成上下文里的 `shared/banner.txt` 去找。需要上一级目录的文件，正确做法是把上下文设成上一级目录（`docker build -f app/Dockerfile ..`），或者把文件复制进项目里。

**规则 5：被 .dockerignore 排除的文件，COPY 不到**

```
not found
```

看到 `COPY` 报 `"/xxx": not found`，而文件明明在磁盘上，第一反应：去查 `.dockerignore` 是不是把它排除了。新版 Docker 还会多给一条提示 `CopyIgnoredFile`。

两个以后会学的参数，先认识一下：

- `COPY --chown=<用户>:<组> <源> <目标>`：复制时直接改文件属主，Docker 第 7 课（非 root 用户）详讲。
- `COPY --from=<构建阶段名> <源> <目标>`：从另一个构建阶段复制，Docker 第 8 课（多阶段构建）详讲。

### 2.6 ADD：比 COPY 多两个功能

ADD 的写法和 COPY 一样，但它多了两个「自动」行为：

**功能 1：本地 tar 压缩包自动解压**

```dockerfile
ADD site.tar.gz /usr/share/nginx/html/
```

- `site.tar.gz` 是上下文里的一个压缩包。
- ADD 发现它是 tar 格式（`.tar`、`.tar.gz`、`.tgz`、`.tar.bz2`、`.tar.xz`），会**自动解压**到目标目录。
- 压缩包里的目录结构原样保留：包里是 `index.html`、`assets/app.css`，结果就是 `/usr/share/nginx/html/index.html`、`/usr/share/nginx/html/assets/app.css`。
- 压缩包文件本身**不会**出现在镜像里。

对比：`COPY site.tar.gz /usr/share/nginx/html/` 只会得到一个 `/usr/share/nginx/html/site.tar.gz` 文件，不解压。

注意：**`.zip` 不会被自动解压**，ADD 只认 tar 系列。

**功能 2：从 URL 下载**

```dockerfile
ADD https://example.com/tool.tar.gz /tmp/
```

- 从网上下载文件放进镜像。注意：URL 下载的压缩包**不会**自动解压。
- 默认不校验文件有没有被篡改，这是供应链安全隐患。新版 Docker 支持 `ADD --checksum=sha256:<哈希值> <URL> <目标>` 校验，Docker 第 15 课（镜像安全）再展开。

**结论（生产规范，也是面试标准答案）：**

- 默认一律用 **COPY**：行为简单、可预期，读代码的人一眼就知道它只是复制。
- **只有「把本地 tar 包解压进镜像」这一种情况用 ADD。**
- 用 ADD 复制普通文件/目录，hadolint 会报 `DL3020: Use COPY instead of ADD for files and folders`。

### 2.7 .dockerignore 不是万能的

`.dockerignore` 只能防止「不小心」把密钥复制进去。如果 Dockerfile 里明确写了 `COPY secret.key ./`，密钥照样进镜像，而且**以后再 `RUN rm secret.key` 也删不掉**——它还留在之前那一层里，任何人都能把那一层导出来看。构建时真的需要密钥（比如拉私有依赖），要用 BuildKit 的 secret 挂载，后面的课会讲。

---

## 3. 常见坑

1. **只写了 `*.log`，以为所有日志都排除了。** `*.log` 只管根目录，子目录要用 `**/*.log`。
2. **`!` 例外写在排除规则上面。** 规则从上往下执行，后面的覆盖前面的。例外要写在下面。
3. **`COPY static ./` 以为会得到 `./static/`。** COPY 目录只复制内容。要保留目录名就写 `COPY static/ ./static/`。
4. **目标目录不以 `/` 结尾。** `COPY a.txt b.txt ./docs` 不报错，但 docs 成了一个文件。目标是目录就以 `/` 结尾。
5. **用 ADD 复制普通文件，或用 COPY 复制要解压的 tar 包。** 前者被 hadolint 拦下；后者镜像里只多了一个没用的压缩包。

---

## 4. 练习（3 道）

| 文件 | 类型 | 要做什么 |
|---|---|---|
| `ex1-dockerignore/.dockerignore` | 填空 | 4 个 TODO，共 5 行：排除 .git、.env、所有层级的 .log、notes 目录（保留 CHANGELOG.md） |
| `ex2-copy-fix/Dockerfile` + `ex2-copy-fix/.dockerignore` | 改错 | 4 处错误，每处都标了「错误 N」和错误类型 |
| `ex3-vendor-site/Dockerfile` + `ex3-vendor-site/.dockerignore` | 小实战 | 把供应商的 site.tar.gz 打包成 nginx 镜像：替换配置、构建时校验、白名单 .dockerignore |

三道题的 `.dockerignore` 都是**隐藏文件**：终端用 `ls -a` 看，Finder 里按 `Cmd + Shift + .` 显示隐藏文件。在 Zed 里直接 `zed ex1-dockerignore/.dockerignore` 打开。

每道题的要求都写在文件的注释里。**先做题，再看 `SOLUTION_做完再看.md`。**

### 怎么检查

```bash
cd ~/Dev/devops-drills/day21-docker-dockerignore-copy-add
bash check.sh        # 检查全部
bash check.sh 2      # 只检查第 2 题
```

- 需要 Docker Desktop 正在运行（菜单栏鲸鱼图标不动了才算启动完成），以及 hadolint（`brew install hadolint`）。
- 第一次运行会拉 `nginx:1.27-alpine` 和 `alpine:3.20` 两个镜像，等一会儿。
- check.sh 会在**临时目录的副本**里造出 `.git`、`.env`、日志、草稿等「垃圾文件」来测你的规则。你的仓库里不会多出任何文件，检查完临时目录和镜像都会删除。
- 每个 ✗ 后面都写了是哪个 TODO / 哪个错误、该往哪改。

### 做完之后

```bash
cd ~/Dev/devops-drills
git add day21-docker-dockerignore-copy-add
git commit -m "day21 dockerignore copy add"
git push
```
