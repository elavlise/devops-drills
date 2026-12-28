# 练习 2：改错。共 4 处错误：3 处在本文件，1 处在同目录的 .dockerignore（隐藏文件，用 ls -a 才看得到）。
# 只改标了「错误 N」的那一行，其他行不要动。
#
# 目标：构建出的镜像里，/app 下面必须正好是这 5 个文件：
#   /app/config/app.conf
#   /app/static/index.html
#   /app/docs/guide.txt
#   /app/docs/faq.txt
#   /app/banner.txt
#
# 检查：在课程文件夹里运行  bash check.sh 2

FROM alpine:3.20
WORKDIR /app

# 错误 1（指令选错了）：这里只是复制一个普通目录，既不用解压，也不是从网上下载
COPY config/ ./config/

# 这一行本身是对的，别改。但它现在会 build 失败 —— 原因是错误 2，在 .dockerignore 里
COPY assets/banner.txt ./

# 错误 3（复制目录的规则没搞懂）：期望得到 /app/static/index.html，现在得到的却是 /app/index.html
COPY static ./static/

# 错误 4（目标路径的写法）：期望 /app/docs 是一个目录、里面有两个文件；现在 /app/docs 变成了一个普通文件
COPY guide.txt faq.txt ./docs/

CMD ["find", "/app", "-type", "f"]
