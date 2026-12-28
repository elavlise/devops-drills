# Day 21 参考答案（做完再看）

## 练习 1：ex1-dockerignore/.dockerignore

只列出 TODO 下面要写的行（注释保留原样）：

```
Dockerfile
.dockerignore

# TODO 1
.git

# TODO 2
.env

# TODO 3
**/*.log

# TODO 4
notes
!notes/CHANGELOG.md
```

为什么这样写：

- `.git`：整个 git 目录。不写的话，网站上 `/.git/` 能被人下载，用工具可以还原出完整代码和所有历史提交（包括曾经提交过又删掉的密码）。另外 `.git` 每次 commit 都变，会让 `COPY . ` 的缓存每次失效。
- `.env`：密码文件，不解释。
- `**/*.log`：`**/` 表示任意层级目录（包括 0 层），所以根目录的 `debug.log` 和 `logs/app.log` 都能匹配。
- `notes` + `!notes/CHANGELOG.md`：先排除整个目录，再用例外把一个文件放回来。**顺序不能反**：规则从上往下执行，后写的覆盖先写的。

捷径写法和代价：

- `*.log`：**check.sh 判失败**。只排除根目录的 `debug.log`，`logs/app.log` 照样进镜像。
- `!notes/CHANGELOG.md` 写在 `notes` 上面：**check.sh 判失败**。例外被后面的 `notes` 覆盖，CHANGELOG 也被排除了。
- `notes/todo.md`（只排除那一个文件，不排除整个目录）：**check.sh 判通过**，但不规范：以后有人在 notes 里新建 `salary.md`，它会默认被公开。「默认排除、按需放行」才是安全的方向。
- `.env*`：**check.sh 判通过**，还顺带排除了 `.env.local`、`.env.production`，实战中其实常这么写。代价是也会排除 `.env.example` 这种本来想留的样例文件——知道这一点就行。

## 练习 2：ex2-copy-fix

`Dockerfile` 改后（只看指令行）：

```dockerfile
FROM alpine:3.20
WORKDIR /app

COPY config/ ./config/
COPY assets/banner.txt ./
COPY static/ ./static/
COPY guide.txt faq.txt ./docs/

CMD ["find", "/app", "-type", "f"]
```

`.dockerignore` 改后：

```
*.log
assets/*.psd
```

逐个解释：

- **错误 1**：`ADD config/ ./config/` → `COPY config/ ./config/`。只是复制普通目录，用 COPY。ADD 的「自动解压」「URL 下载」这里一个都用不到，用了只会让读代码的人多想一步：这里是不是有压缩包？hadolint DL3020。
- **错误 2**：`assets` → `assets/*.psd`。原来那行把整个 assets 目录排除了，`COPY assets/banner.txt` 就报 `not found`。改成只排除 assets 目录下 `.psd` 结尾的设计稿。
- **错误 3**：`COPY static ./` → `COPY static/ ./static/`。COPY 一个目录只会复制它的**内容**，不会复制目录本身，所以要在目标里把 `static/` 写出来。
- **错误 4**：`./docs` → `./docs/`。目标不以 `/` 结尾时，新版 Docker 会生成一个名叫 docs 的**文件**（内容是最后一个源文件），不报错。hadolint DL3021 能拦下。

捷径写法和代价：

- 错误 2 直接删掉 `assets` 那一行：构建能过，但 **check.sh 判失败**——设计稿 logo.psd 会进构建上下文。真实项目里 .psd 动辄几百 MB，每次构建都要传一遍。
- 错误 3 写成 `COPY static /app/static`（不带结尾 `/`）：**check.sh 判通过**。因为源是目录时，目标会被当成目录来建，结果正确。但按「目标是目录就以 / 结尾」的统一习惯写，永远不用想这一层。

## 练习 3：ex3-vendor-site

`Dockerfile`（只看指令行）：

```dockerfile
FROM nginx:1.27-alpine
COPY default.conf /etc/nginx/conf.d/default.conf
RUN nginx -t
COPY robots.txt /usr/share/nginx/html/robots.txt
ADD site.tar.gz /usr/share/nginx/html/
```

`.dockerignore`：

```
*
!default.conf
!robots.txt
!site.tar.gz
```

为什么这样写：

- `COPY default.conf /etc/nginx/conf.d/default.conf`：目标写完整文件路径，直接覆盖 nginx 自带的 default.conf。
- `RUN nginx -t`：在**构建时**校验配置。配置写错，`docker build` 直接失败，错误在 CI 里就被拦下，不会等到部署后容器起不来才发现。这是生产 Dockerfile 的常见做法。
- `COPY robots.txt ...`：普通文件，用 COPY。
- `ADD site.tar.gz /usr/share/nginx/html/`：本地 tar 包要解压，这是 ADD **唯一**该用的场景。hadolint 对 tar 包的 ADD 不报 DL3020。
- **顺序**：配置很少改，放前面；site.tar.gz 每周都变，放最后。这样每周更新网站时，前面三层（FROM、配置、nginx -t、robots）都命中缓存，只有最后一层重建（Docker 第 3 课）。
- **白名单 .dockerignore**：构建只需要 3 个文件，就只放 3 个文件进来。以后目录里多了什么 .env、草稿、日志，默认都进不来。

捷径写法和代价：

- `COPY . /usr/share/nginx/html/`：**check.sh 判失败**（验收 6），.env、草稿全被公开，而且压缩包也没解压。
- `COPY site.tar.gz /tmp/` 再 `RUN tar -xzf /tmp/site.tar.gz -C /usr/share/nginx/html/ && rm /tmp/site.tar.gz`：**check.sh 判失败**（验收 5 只认 ADD 这一行）。即使不看检查器，这个写法也有真实代价：`rm` 只是在新的一层里标记删除，压缩包仍然留在 COPY 那一层里，镜像白白大了一个压缩包的体积。
- 不写 `RUN nginx -t`：**check.sh 判失败**（验收 3）。镜像能构建，但配置写错时要等容器启动失败才知道。
- 把 ADD 放在最前面：**check.sh 判失败**（验收 7）。功能没问题，但每周更新网站时后面每一层都要重建。

---

## 面试题

### 面试题 1：COPY 和 ADD 有什么区别？什么时候用 ADD？

参考回答：

> 两者都能把构建上下文里的文件复制进镜像。ADD 多了两个功能：一是本地的 tar 压缩包（tar、tar.gz、tgz 等）会被自动解压到目标目录；二是源可以是 URL，ADD 会去下载。
> 最佳实践是默认用 COPY，因为它的行为单一、可预期。只有需要把本地 tar 包解压进镜像时才用 ADD。从 URL 下载我一般不用 ADD，而是用 RUN 配合 curl 下载并校验 sha256，或者用 ADD 的 --checksum 参数，否则下载内容被篡改了也发现不了。hadolint 的 DL3020 规则就是专门查「用 ADD 复制普通文件」的。

加分点：说出 zip 不会被自动解压、URL 下载的压缩包也不会被解压。

### 面试题 2：什么是 build context？.dockerignore 有什么用？

参考回答：

> build context 是 docker build 命令最后那个路径参数指定的目录，构建时整个目录会被打包发给 Docker 引擎，Dockerfile 里的 COPY 和 ADD 只能从这里取文件。
> .dockerignore 放在 context 根目录，用来把不需要的文件排除在 context 之外，作用有三个：一是减小 context，构建更快；二是避免 .git、日志这类经常变的文件让 COPY 层的缓存失效；三是防止 .env、密钥这类敏感文件被复制进镜像。
> 我习惯用白名单写法：第一行写 * 排除一切，再用 ! 把构建真正需要的文件放回来，这样以后目录里新增了什么敏感文件也默认不会进镜像。

可能的追问：「.dockerignore 能保证密钥不进镜像吗？」
答：不能。它只防「不小心」。Dockerfile 里显式 COPY 了密钥，它照样进镜像，而且后面 RUN rm 也删不掉（还留在之前的层里）。构建时需要密钥要用 BuildKit 的 `RUN --mount=type=secret`，密钥只在那一步可见，不会写进任何层。
