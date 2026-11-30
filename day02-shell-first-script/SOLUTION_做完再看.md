# Day 02 参考答案（5 题全部 ✓ 之后再看）

先自己做完再看这里。只看答案不动手写，等于没练。

---

## 第 1 题 ex01_hello.sh

```bash
#!/usr/bin/env bash
# 第一个可执行脚本
set -euo pipefail

printf 'Hello, DevOps!\n'
```

然后在终端执行：

```bash
chmod +x ex01_hello.sh
./ex01_hello.sh
```

为什么这样写：
- shebang 必须是第 1 行第 1 个字符，否则内核不认，`./ex01_hello.sh` 会交给当前 shell（zsh）去猜着执行。
- `#!/usr/bin/env bash` 而不是 `#!/bin/bash`：在 Mac 上能用到 Homebrew 的 bash 5，在 Linux 发行版和容器里也都能找到 bash。
- `printf` 的格式字符串用单引号，因为里面没有变量，而且 `!` 在交互式 zsh 的双引号里会触发历史展开（脚本里不会，但养成单引号习惯更省心）。
- `chmod +x` 给所有人加执行权限。仓库里的脚本这样就够了。如果你想更精确，`chmod 755` 的效果一样（主人 rwx，其他人 r-x）。

能跑但不规范的写法：
- 没有 shebang，每次都 `bash ex01_hello.sh`。能跑，但别人不知道这个文件该用什么解释器，而且没法直接作为命令调用（比如放进 PATH、写进 Dockerfile 的 `ENTRYPOINT`）。
- `chmod 777`：给所有人写权限，任何用户都能改你的脚本，等于留了一个提权口子。**永远不要用 777。**

---

## 第 2 题 ex02_variables.sh

```bash
#!/usr/bin/env bash
set -euo pipefail

app_name="web-api"
version="1.4.2"
env_name="staging"
artifact="${app_name}_v${version}.tar.gz"

printf 'Deploying %s v%s to %s\n' "$app_name" "$version" "$env_name"
printf 'Artifact: %s\n' "$artifact"
```

为什么这样写：
- `app_name="web-api"` 等号两边不能有空格，这是 Bash 语法规定。
- `${app_name}_v${version}`：`_` 和 `v` 都能出现在变量名里。如果写成 `$app_name_v$version`，Bash 会去找一个叫 `app_name_v` 的变量，在 `set -u` 下直接报错退出。
- 用 `printf` 的 `%s` 占位符传参，变量不进格式字符串。万一某个值里有 `%`，也不会把输出搞乱。
- 变量名用 `env_name` 而不是 `env`：`env` 是系统命令名，起同名变量虽然不会出错，但读代码的人容易看混。

能跑但不规范的写法：
- `artifact="web-api_v1.4.2.tar.gz"` 写死。今天能跑，下次改版本号时，你得记得改两个地方。漏改一个，就会部署出错的包。**同一个事实只在一处定义。**
- `printf "Deploying $app_name v$version to $env_name\n"`：把变量拼进格式字符串。shellcheck 会报 SC2059。

---

## 第 3 题 ex03_quoting.sh

```bash
#!/usr/bin/env bash
set -euo pipefail

report_dir="monthly reports"

mkdir -p -- "$report_dir"

printf 'status=ok\n' > "${report_dir}/summary.txt"

# 故意原样输出 $HOME，不展开
# shellcheck disable=SC2016
printf '%s\n' 'Literal: $HOME'

printf 'Saved to: %s\n' "${report_dir}/summary.txt"

today="$(date +%F)"
printf 'Date: %s\n' "$today"
```

为什么这样写：
- `"$report_dir"` 加了双引号，`monthly reports` 作为一个整体传给 mkdir，不会被拆成两个目录。
- `mkdir -p`：目录已经存在也不报错，所以脚本可以重复运行。
- `--` 表示「后面没有选项了」。如果目录名恰好以 `-` 开头（比如 `-backup`），没有 `--` 的话 mkdir 会把它当成选项。今天的变量值是你自己定的，不加也行。但一旦变量来自外部输入，`--` 就是必要的防御。
- `> "${report_dir}/summary.txt"`：整条路径放在一对双引号里，重定向的目标也要加引号。
- `'Literal: $HOME'` 用单引号让 `$HOME` 原样输出。`disable=SC2016` 放在正上方，声明这是故意的。指令只作用于紧跟着的下一行，不影响别的地方。也可以写成 `printf '%s\n' "Literal: \$HOME"`（双引号加反斜杠转义），这样不需要 disable，两种都对。
- `today="$(date +%F)"`：命令替换也要加双引号。这里日期没有空格，不加也能跑，但「一律加」的规则比「判断后再决定加不加」可靠得多。

能跑但不规范的写法：
- `` today=`date +%F` ``：反引号是旧写法，不能嵌套，可读性差，shellcheck 会报 SC2006。
- `mkdir "$report_dir"`（不带 `-p`）：第一次能跑，第二次因为目录已存在报错，`set -e` 让脚本中断。脚本不幂等，在 CI 里重跑就会失败。

---

## 第 4 题 ex04_env_defaults.sh

```bash
#!/usr/bin/env bash
set -euo pipefail

deploy_target="${DEPLOY_TARGET:?DEPLOY_TARGET is required, e.g. DEPLOY_TARGET=prod-cluster}"
log_level="${LOG_LEVEL:-info}"

printf 'log level: %s\n' "$log_level"
printf 'target: %s\n' "$deploy_target"
```

为什么这样写：
- 必填项校验放在最前面。校验失败时 stdout 什么都没打印，调用方（比如 CI）不会拿到半截输出。
- `:?` 后面的错误信息要告诉使用者**怎么修**（给一个例子），而不只是「出错了」。凌晨三点看告警的人会感谢你。
- `:-` 和 `:?` 都带冒号，所以空字符串和没设置被同等对待。`LOG_LEVEL=` 这种「设了但为空」的情况在 CI 里非常常见：比如引用了一个不存在的 secret，得到的就是空字符串。
- 拼写错误 `deploy_tagret` 是 `set -u` 抓出来的。如果没有 `-u`，脚本会成功退出，打印 `target: `（后面是空的），一个错误的部署目标就这样悄悄溜过去了。

能跑但不规范的写法：
- `deploy_target="$DEPLOY_TARGET"`，然后另写 `if [[ -z "$deploy_target" ]]`：在 `set -u` 下，变量没设置时第一行就崩了，报的是 `unbound variable`，你的 if 根本走不到。正确做法要么是 `:?`，要么是 `"${DEPLOY_TARGET:-}"` 加 if 判断（下一课会讲）。
- 删掉 `set -u` 来「解决」unbound variable 报错：这是把烟雾报警器的电池拔了。

---

## 第 5 题 ex05_release_info.sh

```bash
#!/usr/bin/env bash
# 生成 release-info.txt，记录应用名、版本、构建时间和构建人
set -euo pipefail

readonly app_name="${APP_NAME:?APP_NAME is required, e.g. APP_NAME=web-api}"
readonly version="${VERSION:-0.0.1}"
readonly out_dir="${OUT_DIR:-./out}"
readonly out_file="${out_dir}/release-info.txt"

built_at="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
built_by="$(id -un)"
readonly built_at built_by

mkdir -p -- "$out_dir"

printf 'app=%s\nversion=%s\nbuilt_at=%s\nbuilt_by=%s\n' \
  "$app_name" "$version" "$built_at" "$built_by" > "$out_file"

printf 'wrote %s\n' "$out_file"
```

为什么这样写：
- **先校验、后动手**：`:?` 写在 `mkdir` 之前。缺 `APP_NAME` 时脚本直接退出，不留任何半成品目录。
- `readonly app_name="${APP_NAME:?...}"` 可以写在一行，因为右边是参数展开，不是命令替换。展开失败时，非交互式 shell 会直接退出，失败不会被 readonly 吞掉。
- `built_at` 和 `built_by` 是命令替换，所以**先赋值、再 readonly**。如果写成 `readonly built_by="$(id -un)"`，id 失败时 readonly 仍然返回 0，`set -e` 看不到，shellcheck 会报 SC2155。
- `date -u` 用 UTC，格式是 ISO 8601（`2026-11-30T10:00:00Z`）。服务器分布在不同时区时，日志和记录统一用 UTC 才能对得上，结尾的 `Z` 就表示 UTC。
- `out_file` 只定义一次，写文件和打印都用它，保证两处路径一致。
- 一个 printf 写 4 行，用 `>` 覆盖。重复运行，结果都一样。
- 长命令用行尾的 `\` 续行。注意 `\` 后面不能有空格。

再往上一级的生产写法（今天不要求，了解即可）：直接用 `>` 写目标文件时，如果写到一半磁盘满了或进程被杀，会留下一个不完整的文件，而读它的程序以为是完整的。更稳的做法是先写临时文件，再 `mv` 过去。同一个文件系统内的 `mv` 是原子操作，读的人要么看到旧文件，要么看到完整的新文件：

```bash
tmp_file="$(mktemp "${out_dir}/.release-info.XXXXXX")"
printf '...' ... > "$tmp_file"
mv -f -- "$tmp_file" "$out_file"
```

这里还需要用 `trap` 在出错时清理临时文件，第 6 课会讲。

能跑但不规范的写法：
- 先 `mkdir` 再校验 `APP_NAME`：缺参数时会留下一个空的 `out/` 目录，CI 的后续步骤可能误以为构建产物已经生成了。
- 用 `>>`：第二次运行后文件变成 8 行，读这个文件的程序取到的可能是旧版本号。
- `built_by="$USER"`：在 cron、systemd、某些容器里 `USER` 环境变量是不设置的，`set -u` 下会直接崩溃。`id -un` 直接问系统，更可靠。

---

## 面试题

### Q1：`set -euo pipefail` 分别做什么？`set -e` 有哪些情况不生效？

**答**：
- `-e`：任何命令返回非 0 退出码，脚本立即退出，防止在错误状态下继续执行。
- `-u`：引用没定义的变量时报错退出，抓拼写错误和缺失的输入。
- `-o pipefail`：管道中任意一段失败，整个管道的退出码就是非 0。默认只看最后一段，会吞掉前面命令的失败。

`set -e` 不生效的情况：
1. 命令在 `if`、`while`、`until` 的条件里；
2. 命令在 `&&` 或 `||` 的左边（`cmd || true` 就是用来故意忽略失败的写法）；
3. 命令前面带 `!`；
4. 在上面这些位置调用的函数，函数内部的 `-e` 也整体失效；
5. `local/export/readonly x="$(cmd)"` 中 cmd 的失败会被这些内置命令的返回值掩盖。

所以严格模式只是安全网。关键步骤仍然要显式检查结果，并用 shellcheck 兜底。

**加分点**：主动提到第 5 条和 SC2155，说明你真的踩过坑。

### Q2：Shell 里单引号、双引号、不加引号有什么区别？为什么说变量展开都要加双引号？

**答**：
- 单引号：里面的内容完全原样，`$`、反引号、反斜杠都不起作用。
- 双引号：变量 `$var` 和命令替换 `$(cmd)` 会展开，但展开结果作为**一个整体**，不会被拆分，也不会做通配符匹配。
- 不加引号：展开后的结果还要经过**单词拆分**（按空格、制表符、换行拆成多个参数）和**通配展开**（`*`、`?` 去匹配文件名）。

所以 `rm -rf $dir` 在 `dir="my files"` 时会删除 `my` 和 `files` 两个东西；`dir` 为空时还可能变成对当前目录的操作。加双引号能保证一个变量永远是一个参数。

**加分点**：举 Steam 的 `rm -rf "$STEAMROOT/"*` 事故，并给出修法 `"${STEAMROOT:?}/"*`。这能说明你知道引号只解决一半的问题，另一半要靠校验变量非空。
