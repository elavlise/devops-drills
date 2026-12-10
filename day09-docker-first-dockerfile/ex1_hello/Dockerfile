# 练习 1（填空）：写出你的第一个 Dockerfile
#
# 目标：做一个镜像，启动后自动运行 hello.sh。
# 每个 TODO 只需要写 1 行。写在对应 TODO 的下面。
#
# 手动试跑（在 day09-docker-first-dockerfile 目录下）：
#   docker build -t day09-ex1 ex1_hello
#   docker run --rm day09-ex1
# 期望输出：
#   Hello from Day 9
#   日志目录已就绪

# TODO 1（FROM）：用 ubuntu 的 24.04 版本作为基础镜像
FROM ubuntu:24.04

# TODO 2（RUN）：构建时创建目录 /app/logs（父目录 /app 也还不存在，想想 mkdir 要加哪个参数）
RUN mkdir -p /app/logs

# TODO 3（COPY）：把同目录的 hello.sh 复制到镜像里的 /app/hello.sh
COPY hello.sh /app/hello.sh

# TODO 4（CMD）：容器启动时用 bash 运行 /app/hello.sh
#               要求用 JSON 数组写法（方括号 + 双引号）
CMD [ "bash", "/app/hello.sh" ]
