# 练习 3：小实战 —— 把供应商交付的静态网站打包成 nginx 镜像
#
# 场景：供应商每周发来一个 site.tar.gz（网站的全部文件）。你负责：
#   - 用自己维护的 default.conf 替换 nginx 默认配置
#   - 构建时就校验 nginx 配置：配置写错就让 build 直接失败，别等上线才发现
#   - 放一个 robots.txt
#   - 把 site.tar.gz 解压到 nginx 的网站根目录
# 同目录的 .dockerignore（隐藏文件）里也有 TODO，两个文件都要写。
#
# 验收标准（check.sh 会逐条查）：
#   1. 基础镜像是 nginx:1.27-alpine
#   2. 镜像里的 /etc/nginx/conf.d/default.conf 是本目录的 default.conf
#   3. 构建过程中执行了 nginx -t
#   4. /usr/share/nginx/html/robots.txt 存在
#   5. /usr/share/nginx/html/ 下有解压出来的 index.html 和 assets/app.css，
#      并且没有 site.tar.gz 这个压缩包本身
#   6. 不许用 COPY . 或 ADD .（只复制需要的文件）
#   7. 变化最频繁的 site.tar.gz 那一步要放在最后（Docker 第 3 课：缓存与层顺序）
#   8. hadolint 零警告
#
# 每个 TODO 下面写 1 行。检查：在课程文件夹里运行  bash check.sh 3

# TODO 1：基础镜像
FROM nginx:1.27-alpine

# TODO 2：把 default.conf 复制成镜像里的 /etc/nginx/conf.d/default.conf
COPY default.conf /etc/nginx/conf.d/default.conf

# TODO 3：在构建时运行 nginx -t 校验配置
RUN nginx -t

# TODO 4：把 robots.txt 复制到 /usr/share/nginx/html/robots.txt
COPY robots.txt /usr/share/nginx/html/robots.txt

# TODO 5：把 site.tar.gz 解压到 /usr/share/nginx/html/（想清楚该用 COPY 还是 ADD）
ADD site.tar.gz /usr/share/nginx/html/

# 不需要写 CMD：nginx 基础镜像自带启动 nginx 的 CMD，会被继承下来。
