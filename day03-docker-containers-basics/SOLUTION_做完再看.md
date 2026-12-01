# Day 03 参考答案（全部 ✓ 之后再看）

---

## 练习 1：`ex1_run.sh`

在 `TODO` 处写：

```bash
docker run --detach \
  --name "$CONTAINER_NAME" \
  --publish 127.0.0.1:8080:80 \
  "$IMAGE"
```

为什么这样写：

- `--detach`：后台运行，脚本不会卡在这一行。
- `--name "$CONTAINER_NAME"`：用变量而不是把 `drill-web` 再写一遍。名字只在一个地方定义，以后改名只改一处，不会出现"上面删的是 A、下面起的是 B"这种 bug。
- `--publish 127.0.0.1:8080:80`：只绑定本机回环地址。写成 `8080:80` 也能通过检查，但它会监听所有网卡，同一网络里的人都能访问你的服务。更要命的是在 Linux 服务器上，Docker 的端口映射会直接改 iptables，**绕过 ufw 防火墙规则**——你以为防火墙挡住了，其实端口已经对公网开放。只在本机用的服务一律绑 `127.0.0.1`。
- 镜像放在最后，所有选项在它前面。
- 每个选项一行、用 `\` 续行：一行一个改动点，git diff 一目了然。

"能跑但不规范"的写法：

```bash
docker run -d --name drill-web -p 8080:80 nginx
```

代价：① 没写 tag，等于 `nginx:latest`，哪天大版本升级就可能直接不兼容；② 名字和镜像写死，不用上面定义的变量；③ 端口对所有网卡开放；④ 短选项在脚本里可读性差。

---

## 练习 2：`ex2_inspect.sh`

修好后的完整脚本：

```bash
#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 ]]; then
  echo "用法: $0 <容器名>" >&2
  exit 2
fi
name="$1"

status=$(docker inspect --format '{{.State.Status}}' "$name")

# shellcheck disable=SC2016
os=$(docker exec "$name" sh -c '. /etc/os-release && printf "%s\n" "$PRETTY_NAME"')

last_log=$(docker logs --tail 1 "$name" 2>&1)

printf 'status=%s\nos=%s\nlast_log=%s\n' "$status" "$os" "$last_log"
```

4 个 bug 逐个讲：

1. **参数校验**：`set -u` 下直接读 `$1`，没参数时报 `$1: unbound variable`，用户看不懂。先判断 `$#`，给出明确用法，退出码用 `2`——这是 Unix 惯例里"用法错误"的退出码（`1` 一般表示"执行失败"），调用方据此能区分"我调用错了"和"程序跑挂了"。错误信息打到 stderr（`>&2`），这样别人用 `$(...)` 捕获你的输出时不会把错误信息当成数据。
2. **写死的容器名**：参数收进来了却没用，是代码审查里非常常见的一类 bug。check.sh 故意用另一个容器名测试，就是为了抓它。
3. **`-it`**：`-t` 要求标准输入是一个真正的终端，CI、cron、`$(...)` 里都不是。这里只需要拿命令的输出，不需要交互，`-i` 和 `-t` 都不要。
4. **日志**：`2>&1` 把 stderr 合并进来，`--tail 1` 让 Docker 只读最后一行，而不是读出全部日志再在管道里丢掉。

关于 `set -e` 与"容器不存在"：`status=$(docker inspect ... "$name")` 这种"单独的赋值语句"里，命令替换失败会让整条语句失败，`set -e` 会让脚本立即退出。但要记住一个坑：`local status=$(...)` 或 `export status=$(...)` 会**吞掉**失败（因为 `local`/`export` 本身成功了），在函数里要先 `local status` 再单独赋值。这就是 shellcheck 的 SC2155。

---

## 练习 3：`ex3_lifecycle.sh`

```bash
#!/usr/bin/env bash
set -euo pipefail

readonly JOB_NAME="drill-job"
readonly IMAGE="alpine:3.20"

# 第 1 步：清理同名旧容器
if docker container inspect "$JOB_NAME" >/dev/null 2>&1; then
  docker rm -f "$JOB_NAME" >/dev/null
fi

# 第 2 步：后台启动任务容器
docker run --detach --name "$JOB_NAME" "$IMAGE" \
  sh -c 'echo "job started"; sleep 1; echo "job failed: disk full (simulated)" >&2; exit 3' >/dev/null

# 第 3 步：等它结束，拿退出码
exit_code=$(docker wait "$JOB_NAME")

# 第 4 步：取状态
state=$(docker inspect --format '{{.State.Status}}' "$JOB_NAME")

# 第 5 步：打印
echo "state=${state}"
echo "exit_code=${exit_code}"
echo "--- logs ---"
docker logs "$JOB_NAME" 2>&1
echo "--- end ---"

# 第 6 步：删除并确认
docker rm "$JOB_NAME" >/dev/null
leftover=$(docker ps --all --filter "name=^${JOB_NAME}\$" --format '{{.Names}}')
echo "leftover=${leftover}"
```

要点：

- **为什么 `docker run` 后面还要 `docker wait`**：`--detach` 只代表"容器启动成功"。任务本身退出码是 3（失败），但 `docker run --detach` 返回的是 0。很多人写的部署脚本就是在这里"假成功"的——任务明明失败了，流水线一片绿。
- **`exit_code=$(docker wait ...)` 不会触发 `set -e`**：`docker wait` 本身执行成功（返回 0），它只是把容器的退出码"打印"出来。所以脚本能继续往下走，把日志收集完。如果你想让脚本最后以任务的退出码结束，可以在末尾加 `exit "$exit_code"`（本题为了输出格式没有要求）。
- **为什么不能用 `--rm`**：加了它，容器一退出就被删，第 4 步的 `docker inspect` 和第 5 步的 `docker logs` 全都找不到容器，`set -e` 会让脚本直接失败。真实场景里，一次性任务如果需要事后排查，就不要用 `--rm`，而是收集完日志和退出码后自己删。
- **第 6 步用 `docker rm` 而不是 `docker rm -f`**：容器已经退出了，不需要强制。不加 `-f` 的好处是：万一容器因为某种原因还在运行（比如 `docker wait` 被绕过了），`rm` 会报错让你知道，而不是悄悄把一个运行中的任务杀掉。**能不用 force 就不用 force**，这是运维的基本素养。
- **`"name=^${JOB_NAME}\$"`**：`^...$` 锚定为精确匹配，否则 `drill-job-old` 也会被算进去。双引号里 `\$` 表示一个字面的 `$`，`${JOB_NAME}` 正常展开。
- **为什么任务命令中间有 `sleep 1`**：stdout 和 stderr 是两条独立的管道，同一瞬间写入的两行在 `docker logs` 里的先后顺序不保证。加 1 秒间隔是为了让练习的期望输出稳定；真实系统里，判断先后要看 `docker logs --timestamps` 的时间戳。

"能跑但不规范"的写法：

```bash
docker rm -f drill-job || true
docker run -d --name drill-job alpine:3.20 sh -c '...'
sleep 5
docker logs drill-job
```

代价：① `|| true` 吞掉所有错误，包括 Docker 没启动；② 用 `sleep 5` 猜任务多久能跑完——任务慢了就拿到半截日志，快了就白等，正确做法是 `docker wait`；③ 只拿到 stdout 的日志，报错全丢；④ 完全没拿退出码，失败也当成功。

---

## 面试题

### Q1：镜像和容器有什么区别？容器停止后，我在容器里改过的文件还在吗？删除后呢？

参考答案：
镜像是只读的模板，由若干只读层叠成；容器是镜像的一个运行实例——Docker 在镜像之上加一层可写层，再启动一个进程。多个容器可以共享同一个镜像，各自的改动只写在自己的可写层里（写时复制，copy-on-write）。

容器**停止**后，可写层还在，改过的文件都在，`docker start` 后能看到；容器**删除**后，可写层随之删除，改动彻底丢失，镜像本身不受影响。所以需要持久化的数据（数据库文件、上传的文件）必须放在 volume 或 bind mount 里，而不能放在容器的可写层里（第 11 课会讲）。这也是"容器应该是可以随时删掉重建的"这一原则的由来。

### Q2：`docker stop`、`docker kill`、`docker rm -f` 有什么区别？一个容器退出码是 137 说明什么？

参考答案：
- `docker stop`：先给容器的主进程（PID 1）发 SIGTERM，让它有机会优雅退出（关闭连接、写完数据、释放锁），默认等 10 秒，还没退出就发 SIGKILL 强杀。可以用 `--time`（`-t`）调整等待时间。
- `docker kill`：默认直接发 SIGKILL，进程没有任何收尾机会；也可以用 `--signal` 发别的信号（比如让 nginx 重载配置的 SIGHUP）。
- `docker rm -f`：强杀（SIGKILL）后立即删除容器。

退出码 137 = 128 + 9，表示进程被 SIGKILL 杀死。最常见的两个原因：① 容器超出内存限制被内核 OOM killer 杀了，可以用 `docker inspect --format '{{.State.OOMKilled}}'` 确认；② `docker stop` 时程序 10 秒内没处理 SIGTERM，被强杀——这通常说明主进程不是 PID 1 或者没有处理信号（比如用 shell 形式的 CMD 启动，信号发给了 sh 而不是你的程序，第 5 课会讲）。对比：143 = 128 + 15，说明程序收到 SIGTERM 后正常退出了，这才是 `docker stop` 的健康结果。
