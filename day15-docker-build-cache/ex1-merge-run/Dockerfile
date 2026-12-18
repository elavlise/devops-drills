# 练习 1（填空）：把 RUN 写对 —— 不留缓存垃圾、不留「删不掉的大文件」
#
# 场景：做一个带 curl 的小工具镜像。构建时还要「下载一个 30MB 的安装包 → 安装 → 删掉安装包」。
#
# 要求：
#   TODO 1：用【一条】RUN 安装 curl，并且不在镜像里留下 apk 的索引缓存。
#           提示：apk add 有个参数专门干这个（README 2.6 节）。
#           不准写 apk update。
#   TODO 2：下面那三条 RUN 各自生成一层。第一层里有 30MB 的安装包，
#           第三层的 rm 只是「标记删除」，30MB 还躺在第一层里，镜像一点没变小。
#           把三条合并成【一条】RUN，用 && 串起来（可以用 \ 换行，README 2.7 节）。
#           dd 这行是「模拟下载」，照抄即可，不用研究 dd 的参数。
#
# 验收（check.sh 会做）：
#   - 能 build；镜像里 curl 能跑；/opt/tool 目录存在；/tmp/installer.bin 不存在
#   - docker history 里，跟 installer.bin 有关的层都小于 10MB
#   - 文件里没有 apk update，apk add 带了 --no-cache

FROM alpine:3.22

# TODO 1：在下面写一条 RUN，安装 curl
RUN apk add --no-cache curl

# TODO 2：把下面三条 RUN 合并成一条（合并后删掉这三行）
RUN dd if=/dev/urandom of=/tmp/installer.bin bs=1M count=30 && mkdir -p /opt/tool && rm /tmp/installer.bin

CMD ["curl", "--version"]
