# 练习 3（小实战）：给一个 Go Web 服务写 Dockerfile，层顺序要排对。
#
# 项目结构：
#   go.mod          依赖清单 —— 几乎不变
#   main.go         Go 源码 —— 经常变
#   handlers.go     Go 源码 —— 经常变
#   public/         静态网页 —— 前端同事一天改好几次，而且【跟 Go 编译无关】
#
# 程序行为：监听 8080 端口；/healthz 返回 ok；/ 返回 /srv/public 目录里的网页。
#
# 硬性要求：
#   1. 基础镜像 golang:1.25-alpine
#   2. 禁止 COPY . . —— 每类文件按「变化频率」分开复制
#   3. 编译产物放到 /usr/local/bin/web
#   4. 静态网页复制到 /srv/public/（程序写死了这个路径）
#   5. CMD 用 exec 形式（方括号那种）
#
# 验收（check.sh 会真的 build 三次来验证）：
#   - 只改 public/index.html 再 build：go mod download 和 go build 都必须是 CACHED
#   - 只改 main.go 再 build：go mod download 必须是 CACHED，go build 必须重跑
#   - 容器跑起来后 /healthz 返回 ok，/ 返回的网页里有 "Day 15"
#
# 建议（不检查）：每条指令上面写一行注释，说明这一层「多久变一次」。写得出来就说明你懂了。

# TODO 1：基础镜像
FROM golang:1.25-alpine

# TODO 2：工作目录设为 /src
WORKDIR /src

# TODO 3：先【只】复制依赖清单（今天没有 go.sum，只有 go.mod）
COPY go.mod ./

# TODO 4：下载依赖
RUN go mod download

# TODO 5：复制 Go 源码。有两个 .go 文件，一条 COPY 搞定（README 2.8 节：通配符 + 目标以 / 结尾）
COPY *.go ./

# TODO 6：编译，输出到 /usr/local/bin/web
RUN go build -o /usr/local/bin/web .

# TODO 7：复制静态网页目录 public/ 到 /srv/public/
#         想一想：为什么它要排在 go build 之后，而不是跟源码一起复制？
COPY public/ /srv/public/

# TODO 8：用 exec 形式的 CMD 启动 web
CMD [ "web" ]
