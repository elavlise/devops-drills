# Day 06 参考答案（做完再看）

> 先自己写，`check.sh` 全绿之后再来对照。看完答案再抄一遍不算数——关掉这个文件，凭记忆重写一遍才算会了。

---

## 练习 1：第一个 workflow

```yaml
name: day06 hello

on: push

permissions: {}

jobs:
  hello:
    runs-on: ubuntu-24.04
    timeout-minutes: 5
    steps:
      - name: Say hello
        run: echo "Hello, DevOps"
```

为什么这样写：

- `on: push`：最简写法，任何分支 push 都触发。写成 `on: [push]` 或 `on: { push: {} }` 效果一样，但最简单的写法最好读。
- `permissions: {}`：这个 job 只是 echo，不读也不写仓库，所以把 `GITHUB_TOKEN` 的权限全部关掉。题目没要求，但这是生产写法——令牌没有权限，就算 workflow 被人利用也偷不走任何东西。
- `runs-on: ubuntu-24.04`：固定版本，保证可重复。`ubuntu-latest` 能跑，但代价是 GitHub 切换 latest 指向时你的流水线会在你什么都没改的情况下变化。
- `timeout-minutes: 5`：echo 一行字 5 分钟绰绰有余；不写的话默认 360 分钟。
- `echo "Hello, DevOps"`：加引号。不加引号这里也能跑，但逗号、空格、`*` 这类字符在别的场景下会被 shell 拆开或展开，统一加引号是好习惯。

---

## 练习 2：修好写错的 workflow

```yaml
name: day06 info

on: push

permissions: {}

jobs:
  info:
    runs-on: ubuntu-24.04
    timeout-minutes: 5
    steps:
      - name: Show context
        run: |
          echo "sha=${GITHUB_SHA}"
          echo "branch=${GITHUB_REF_NAME}"
          echo "actor=${GITHUB_ACTOR}"

      - name: Write summary
        shell: bash
        run: |
          {
            echo "## day06 info"
            echo "- sha: ${GITHUB_SHA}"
            echo "- branch: ${GITHUB_REF_NAME}"
          } >> "$GITHUB_STEP_SUMMARY"
```

6 处错误逐一说明：

1. `on: pushh` → `on: push`。拼错的事件名 GitHub 不认，actionlint 会直接报。
2. `runs_on` → `runs-on`。GitHub Actions 的键名用连字符，不是下划线。`timeout-minutes`、`runs-on`、`persist-credentials` 都是这个风格。
3. `step:` → `steps:`。少一个 s，GitHub 就当成未知键，job 里等于没有步骤。
4. `echo "sha=${{ github.sha }}"` → `echo "sha=${GITHUB_SHA}"`。`${{ }}` 是生成脚本前的文本替换，放在 run 里就是脚本注入的入口。`github.sha` 本身注入不了，但习惯必须统一：**run 里只用环境变量**。
5. `shell: bash` 缩进少了 2 格，和 `- name:` 对齐了。YAML 里它就不属于这个 step 了，解析直接报错。它必须和 `name:`、`run:` 对齐。
6. 多行命令没写 `|`。没有 `|`，YAML 要么把几行折叠成一行（两个 echo 连成一条命令），要么因为 `- sha: ` 里的「冒号+空格」解析失败。多行脚本一律用 `run: |`。

另外：

- 3 行 summary 用 `{ ... } >> "$GITHUB_STEP_SUMMARY"` 一次性追加，而不是每行重复写一次重定向。只打开文件一次，代码更短，shellcheck 的 SC2129 也不会报警。
- **能跑但不规范的写法**：每行都写 `>> "$GITHUB_STEP_SUMMARY"`。能跑，check.sh 也会判过，但 actionlint 加 shellcheck 会给 SC2129 风格提示，以后改文件名时要改 N 处，容易漏。
- `"${GITHUB_SHA}"` 和 `"$GITHUB_SHA"` 效果一样。带花括号的写法在变量后面紧跟字母或数字时必须用（比如 `"${NAME}_backup"`），统一用花括号就不用考虑这个问题。

---

## 练习 3：仓库冒烟检查

```yaml
name: day06 smoke

on: push

permissions:
  contents: read

defaults:
  run:
    shell: bash

jobs:
  repo-check:
    runs-on: ubuntu-24.04
    timeout-minutes: 5
    steps:
      - name: Checkout
        uses: actions/checkout@v6
        with:
          persist-credentials: false

      - name: Syntax check shell scripts
        run: |
          status=0
          count=0
          while IFS= read -r -d '' file; do
            count=$((count + 1))
            if ! bash -n "$file"; then
              echo "::error file=${file#./}::bash -n failed: ${file}"
              status=1
            fi
          done < <(find . -type f -name '*.sh' -not -path './.git/*' -print0 | sort -z)
          echo "Checked ${count} shell script(s)."
          exit "$status"

  runner-report:
    runs-on: ubuntu-24.04
    timeout-minutes: 5
    steps:
      - name: Runner report
        run: |
          os_name="$(sed -n 's/^PRETTY_NAME="\(.*\)"$/\1/p' /etc/os-release)"
          {
            echo "## Runner report"
            echo ""
            echo "- kernel: $(uname -sr)"
            echo "- os: ${os_name}"
          } >> "$GITHUB_STEP_SUMMARY"
```

逐段解释 "Syntax check shell scripts"：

```bash
status=0                         # 最终退出码，先假设全部通过
count=0                          # 检查了多少个文件，打印出来方便核对
while IFS= read -r -d '' file; do
  # IFS=     不按空格切分，保留文件名里的空格
  # -r       不把反斜杠当转义符
  # -d ''    以 NUL 字符（\0）作为每条记录的结尾，配合 find -print0
  count=$((count + 1))
  if ! bash -n "$file"; then     # bash -n：只检查语法，不执行
    echo "::error file=${file#./}::bash -n failed: ${file}"   # 在 GitHub 页面上生成红色标注
    status=1                     # 记下失败，但继续检查下一个文件
  fi
done < <(find . -type f -name '*.sh' -not -path './.git/*' -print0 | sort -z)
echo "Checked ${count} shell script(s)."
exit "$status"                   # 所有文件检查完之后，统一用 status 决定成败
```

关键点：

- **`-print0` 配合 `read -d ''`**：文件名里什么字符都可能有（空格、换行），只有 NUL（`\0`）不可能出现在文件名里，所以用它分隔是唯一完全安全的做法。
- **`if ! bash -n ...` 而不是直接 `bash -n "$file"`**：顶层设了 `shell: bash`，脚本带 `-e`，直接写的话第一个坏文件就会让整个脚本退出，后面的文件根本没检查。放进 `if` 条件里，`-e` 不会触发，你就能记录失败、继续检查，最后统一用 `exit "$status"` 退出。这就是「检查完所有文件、报出每个坏文件」。
- **`< <(...)`（进程替换）而不是 `find ... | while ...`**：管道会让 while 跑在子 shell 里，循环里改的 `status`、`count` 在循环结束后就丢了。进程替换让 while 跑在当前 shell。
- **`-not -path './.git/*'`**：`.git` 目录是 git 的内部数据，不是你的代码，不检查。
- **`| sort -z`**：让检查顺序固定，每次运行的日志顺序一样，方便对比。
- **`persist-credentials: false`**：这个 job 只读代码，不需要把令牌留在 `.git/config` 里。

**能跑但不规范 / 直接错误的写法，点名：**

| 写法 | 问题 |
|---|---|
| `find . -name '*.sh' -exec bash -n {} \;` | **假绿**：`-exec ... \;` 不管命令成功失败，find 都返回 0。坏文件的报错会打印出来，step 却显示成功。check.sh 会判失败 |
| `find . -name '*.sh' -exec bash -n {} +` | 退出码会传出来，但 `bash -n a.sh b.sh c.sh` **只检查第一个文件**，后面的文件被当成脚本参数，根本没检查 |
| `for f in $(find . -name '*.sh'); do ...` | 文件名有空格就被拆成几段，`sub dir/ok.sh` 变成 `sub` 和 `dir/ok.sh` 两个不存在的文件 |
| 循环里直接写 `bash -n "$f"`（不放进 if） | 有 `-e`，第一个坏文件就退出，后面的坏文件发现不了，要修好几轮才能全部修完 |
| `find ... -print0 \| xargs -0 -r -n1 bash -n` | **这个是对的**：xargs 会跑完所有文件，任何一次失败最终返回 123。一行就能写完，可以用。缺点是没法自定义 `::error` 标注 |

"Runner report"：

- `sed -n 's/^PRETTY_NAME="\(.*\)"$/\1/p' /etc/os-release`：`-n` 默认不打印任何行，`s/.../.../p` 只打印替换成功的那一行，`\(.*\)` 捕获引号里面的内容。结果就是 `Ubuntu 24.04.x LTS`。
- 也可以写成 `(. /etc/os-release && echo "$PRETTY_NAME")`，用 source 读取文件（os-release 本身就是合法的 shell 变量赋值）。能跑，但 shellcheck 会给 SC1091 提示（不跟踪被 source 的文件），而且 source 一个文件等于执行它，原则上不应该 source 你不控制的文件。
- `{ ... } >> "$GITHUB_STEP_SUMMARY"` 同练习 2。

为什么顶层 `permissions: contents: read`：checkout 需要读仓库内容，除此之外什么都不需要。显式写出来还有一个好处：审阅的人一眼就知道这个 workflow 能干什么、不能干什么。

---

## 面试题

### 面试题 1：CI、持续交付、持续部署有什么区别？

**参考答案**：

- **CI（持续集成）**：开发者频繁地把代码合入主干，每次提交都自动运行构建和测试，尽早发现集成问题。产出的是「这次提交是否健康」的反馈。
- **持续交付（Continuous Delivery）**：在 CI 的基础上，每次通过检查的提交都会自动生成可部署的产物（镜像、包），并能自动部署到测试或预发环境，**上生产需要人工审批**。保证主干随时可发布。
- **持续部署（Continuous Deployment）**：连生产部署也全自动，通过所有检查就直接上线，不需要人工审批。要求测试覆盖率高、有完善的监控和快速回滚能力。
- 加分点：受监管行业（政府、金融）通常停在持续交付，因为有变更审批要求。在 GitHub Actions 里可以用 environments 加 required reviewers 实现「自动构建 + 人工批准上线」。

### 面试题 2：GitHub Actions 里 workflow、job、step 是什么关系？两个 job 能直接共享文件吗？

**参考答案**：

- **workflow**：一个 `.github/workflows/*.yml` 文件，由事件（`on:`）触发，包含一个或多个 job。
- **job**：在一台 runner 上执行的一组 step。不同 job **默认并行**，可以用 `needs:` 声明依赖，让它们顺序执行。
- **step**：job 里按顺序执行的单个步骤，要么 `run` 一段 shell，要么 `uses` 一个 action。同一个 job 的 step 共享同一台机器的文件系统和工作目录。任何 step 的退出码非 0，默认后续 step 不再执行，job 失败。
- **不能直接共享文件**：每个 job 跑在一台全新的、隔离的 runner 上，job 结束后机器就被销毁。要在 job 之间传东西：
  - 文件用 `actions/upload-artifact` / `actions/download-artifact`
  - 少量字符串值用 job outputs（`jobs.<id>.outputs` 配合 `needs.<id>.outputs.xxx`）
  - 依赖缓存用 `actions/cache`（它是加速用的，不能保证一定命中，不能当成传数据的通道）
