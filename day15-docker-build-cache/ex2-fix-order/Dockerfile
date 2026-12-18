# 练习 2（改错）：这个 Dockerfile 能 build、能跑，但缓存全废了 —— 改一个字就全部重来。
#
# 背景：公司的 Go 项目在 go mod download 时要用 git 拉依赖（golang:alpine 镜像默认没有 git），
# 所以要先装 git。这个练习的小程序其实没有第三方依赖，但请按真实项目的写法来。
#
# 一共 3 处错误，位置和类型都标出来了。改完后：
#   - 改 main.go 再 build：apk add 和 go mod download 两步必须是 CACHED，只有 go build 重跑
#   - docker run 输出 Hello, DevOps!，镜像里 git 能用
#
# 注意：这个程序没有第三方依赖，所以【没有 go.sum 文件】。
# 真实项目会有 go.sum，那时候写 COPY go.mod go.sum ./ —— 今天只复制 go.mod。

FROM golang:1.25-alpine
WORKDIR /src

# ⚠️ 错误 1【层顺序】：一上来就把全部源码复制进去，
#    后面所有步骤（装 git、下载依赖）都挂在「源码」这一层上面。改一行代码 = 全部重来。
#    应该先只复制什么？源码要等到什么时候才复制？


# ⚠️ 错误 2【缓存陷阱 + 多余的层】：这一行有问题（README 2.6 节）。
# RUN apk update
# ⚠️ 错误 3【层顺序】：装 git 这种「几个月都不变」的步骤，应该放在哪里？
RUN apk add --no-cache git
COPY go.mod ./
RUN go mod download
COPY . .
RUN go build -o /usr/local/bin/greet .


CMD ["greet"]
