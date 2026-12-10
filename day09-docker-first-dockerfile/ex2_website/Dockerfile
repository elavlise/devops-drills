# 练习 2（改错）：这个 Dockerfile 有 4 处错误，逐个改对
#
# 目标：用 nginx 发布 site/ 目录里的网页，并且提供一个 /version.txt 显示版本号。
# 直接修改下面的指令行，不需要增加新的指令。
#
# 手动试跑（在 day09-docker-first-dockerfile 目录下）：
#   docker build -t day09-ex2 ex2_website
#   docker run --rm -d --name day09-web -p 8080:80 day09-ex2
#   curl http://localhost:8080/              期望：看到 day09-site-ok
#   curl http://localhost:8080/version.txt   期望：version=1.0
#   docker rm -f day09-web                   用完删掉

# 错误 1（版本没有固定）：没写 tag，等于 latest，哪天构建出来的东西变了你都不知道。
#        改成 1.30-alpine 这个 tag。
FROM nginx:1.30-alpine

# 错误 2（目标路径不对）：就算容器能启动，访问首页看到的也是 nginx 自带的欢迎页。
#        nginx 官方镜像默认从哪个目录读网页？README 第 4 节有。
COPY site/ /usr/share/nginx/html/

# 错误 3（指令用错）：生成版本文件是「构建时」就该做完的事，这里用的指令却是「启动时」才执行的。
#        只改指令名，后面的命令是对的，照抄即可（> 表示把输出写进文件，Linux 第 4 课详讲）。
RUN echo "version=1.0" > /usr/share/nginx/html/version.txt

# 错误 4（引号不对）：JSON 数组有严格的引号要求。现在这样写，容器一启动就会退出。
CMD ["nginx", "-g", "daemon off;"]
