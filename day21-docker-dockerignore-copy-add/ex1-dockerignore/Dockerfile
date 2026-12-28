# 练习 1 的 Dockerfile —— 已写好，不用改。
# 它把整个构建上下文（本文件夹）复制进 nginx 的网站根目录，
# 也就是说：凡是没被 .dockerignore 排除的文件，都会被 nginx 公开给全世界访问。
FROM nginx:1.27-alpine
COPY . /usr/share/nginx/html/
