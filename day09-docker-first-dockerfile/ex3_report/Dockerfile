# 练习 3（小实战）第一部分：做一个自带 jq 的「服务清单」工具镜像
#
# 场景：同事的电脑上没装 jq，跑不了 report.sh。你把 jq、脚本、数据一起打进镜像，
#       任何有 Docker 的机器都能直接跑。
#
# 写完这个文件后，继续写同目录的 build_and_run.sh。
# 期望输出：
#   == 启用的服务 ==
#   web 80
#   api 8080

# TODO 1：基础镜像用 ubuntu:24.04
FROM ubuntu:24.04

# TODO 2：安装 jq。要求：
#   - 更新软件列表、安装、清理列表，三步写在同一条 RUN 里，用 && 和 \ 连接
#   - 安装时不询问确认，并且不装「推荐」的额外软件包
#   （README 第 3 节有装 curl 的例子，理解后自己写，不要复制）
RUN apt-get update \
    && apt-get install -y --no-install-recommends jq \
    && rm -rf /var/lib/apt/lists/*

# TODO 3：把工作目录设为 /app
WORKDIR /app

# TODO 4：用一条 COPY，把 report.sh 和 services.json 复制到当前工作目录
COPY report.sh services.json ./

# TODO 5：容器启动时用 bash 运行 report.sh（JSON 数组写法）
CMD [ "bash", "/app/report.sh" ]
