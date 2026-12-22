# Day 18 参考答案 · 做完再看

先自己做、先让 `check.sh` 全过，再来对答案。

---

## 练习 1：`.github/workflows/day18-ex1-runner.yml`

```yaml
name: day18-ex1-runner

on:
  push:
    paths:
      - ".github/workflows/day18-ex1-runner.yml"
  workflow_dispatch:

permissions:
  contents: read

jobs:
  inspect:
    runs-on: ubuntu-24.04

    steps:
      - name: Before checkout - workspace is empty
        run: ls -la "$GITHUB_WORKSPACE"

      - name: Checkout
        uses: actions/checkout@v6

      - name: After checkout
        run: |
          pwd
          ls -la
          head -n 5 day18-cicd-runner-checkout/README.md

      - name: Runner info
        run: echo "Runner OS is $RUNNER_OS"
```

为什么这样写：

- `runs-on: ubuntu-24.04`：写死版本，环境可预期；升级时提 PR 改这一行，出问题能一眼看出是升级导致的。
- checkout 放在第二步，是为了让你在日志里**亲眼对比**：第一步 `ls -la` 只有 `.` 和 `..`，第三步才有仓库内容。实际项目里 checkout 基本永远是第一步。
- `run: |` 后面三行会被写进一个临时脚本，用 `bash -e` 执行，任何一条失败整步就失败。
- `head -n 5 day18-cicd-runner-checkout/README.md`：路径相对于工作区，也就是仓库根目录。
- `"Runner OS is $RUNNER_OS"`：变量在双引号里，shellcheck 不报 SC2086。

**能跑但不规范的写法：**

- `runs-on: ubuntu-latest`：今天能跑，但版本会被 GitHub 悄悄换掉。**本课 check.sh 判失败。**
- `uses: actions/checkout@v4`：现在大概率还能跑，但它跑在已弃用的 Node 20 上，迟早要换。**本课 check.sh 判失败。**
- `run: echo Runner OS is $RUNNER_OS`（不加引号）：输出一样，但 actionlint 会通过 shellcheck 报 SC2086。**本课 check.sh 判失败。**
- `run: echo "Runner OS: $RUNNER_OS"`（输出里带冒号+空格）：看着没问题，但 YAML 会把单行 run 的值误认成 `键: 值`，整个 workflow 语法错误、根本不运行。actionlint 会报 `mapping values are not allowed`。这就是题目故意让你输出 `is` 而不是冒号的原因（README 第 3 节）。

---

## 练习 2：`.github/workflows/day18-ex2-fix.yml`

```yaml
name: day18-ex2-fix

on:
  push:
    paths:
      - ".github/workflows/day18-ex2-fix.yml"
  workflow_dispatch:

permissions:
  contents: read

jobs:
  build-info:
    runs-on: ubuntu-24.04                 # BUG 1
    steps:
      - name: Checkout                    # BUG 2：挪到最前面
        uses: actions/checkout@v6

      - name: Show lesson files
        run: ls day18-cicd-runner-checkout

      - name: Two commands
        run: |                            # BUG 3：加 |
          echo "sha=$GITHUB_SHA"
          echo "ref=$GITHUB_REF_NAME"

      - name: Workspace
        run: echo "Workspace is $GITHUB_WORKSPACE"   # BUG 4：加双引号
```

逐个解释：

1. **BUG 1** `ubuntu` 不是合法标签。GitHub 不会报错，job 会一直卡在 Queued，直到超时被取消——在真实工作里这比直接报错更难查。actionlint 能提前发现。
2. **BUG 2** 工作区一开始是空的，`ls day18-cicd-runner-checkout` 会报 `No such file or directory`，退出码非 0，后面的步骤全被跳过。
3. **BUG 3** 没有 `|`，YAML 会把两行折成 `echo "sha=..." echo "ref=..."`，日志里输出 `sha=abc123 echo ref=main`，**步骤还是绿的**。这是今天唯一一个 actionlint 查不出来的 bug，只能靠你知道规则。（如果命令里带「冒号+空格」，比如 `echo "commit: $GITHUB_SHA"`，没有 `|` 时 YAML 会把它当成键值对，直接变成语法错误——那种情况 actionlint 反而能查出来。）
4. **BUG 4** `$GITHUB_WORKSPACE` 不加引号会被 shell 按空格拆开、按通配符展开。这里的路径恰好没有空格所以输出一样，但养成坏习惯，迟早在别的变量上出事。

**能跑但不规范的写法：**

- BUG 3 改成两个单行 step（`run: echo ...` 写两次）：能跑、check.sh 会判失败（要求保留 "Two commands" 这一步并用 `run: |`）。真实工作中也不推荐把逻辑上属于一起的命令拆开。
- BUG 3 改成 `run: echo "sha=$GITHUB_SHA"; echo "ref=$GITHUB_REF_NAME"`：能跑，但 check.sh 判失败，因为命令一多就没法读了。

---

## 练习 3

### 3a：`day18-cicd-runner-checkout/ex3/ci/check-site.sh`

TODO 0（在仓库根目录执行）：

```bash
chmod +x day18-cicd-runner-checkout/ex3/ci/check-site.sh
git add day18-cicd-runner-checkout/ex3/ci/check-site.sh
git ls-files -s day18-cicd-runner-checkout/ex3/ci/check-site.sh   # 开头应是 100755
```

TODO 1、2：

```bash
#!/usr/bin/env bash
set -euo pipefail

site_dir="${1:-site}"
index="$site_dir/index.html"

if [[ ! -f "$index" ]]; then
  echo "ERROR: 找不到 $index" >&2
  exit 1
fi

if ! grep -q '<title>' "$index"; then
  echo "ERROR: $index 缺少 <title>" >&2
  exit 1
fi

echo "OK: $index 检查通过"
```

为什么这样写：

- `[[ ! -f "$index" ]]`：`-f` 判断「存在且是普通文件」，比 `-e`（只判断存在）更准确——如果 `index.html` 恰好是个目录，`-e` 会放过它，后面的 grep 才报错。
- `>&2`：错误信息写到 stderr。调用方（包括 CI 和别的脚本）可以把 stdout 当作「结果」来用，不会被错误信息污染。
- `exit 1`：非 0 退出码是 CI 判断失败的唯一依据。只 echo 一句 ERROR 但不 exit 1，CI 会显示绿色——这是新手最常见的「假通过」。
- `if ! grep -q ...`：`grep -q` 不打印，只用退出码说话。放在 `if` 条件里，就算 grep 没找到（退出码 1），也不会触发 `set -e` 让脚本提前死掉。
- 「先检查、早失败（fail fast）」的结构：每个检查失败就立刻退出，最后一行能执行到就说明全部通过。

**能跑但不规范的写法：**

- `grep '<title>' "$index" > /dev/null` 代替 `grep -q`：效果一样，但 `-q` 更直接。check.sh 不会判失败。
- 不写 `>&2`，错误信息走 stdout：CI 里看日志没区别，但**本课 check.sh 判失败**（要求失败时 stdout 为空）。
- 不 `chmod +x`，在 workflow 里写 `bash ci/check-site.sh site`：GitHub 上能跑通，但**本课 check.sh 判失败**——它绕开了问题而没有解决问题，别人本地 `./ci/check-site.sh` 照样 Permission denied。

### 3b：`.github/workflows/day18-ex3-site-ci.yml`

```yaml
name: day18-ex3-site-ci

on:
  push:
    paths:
      - ".github/workflows/day18-ex3-site-ci.yml"
      - "day18-cicd-runner-checkout/ex3/**"
  pull_request:
    paths:
      - ".github/workflows/day18-ex3-site-ci.yml"
      - "day18-cicd-runner-checkout/ex3/**"
  workflow_dispatch:

permissions:
  contents: read

defaults:
  run:
    shell: bash
    working-directory: day18-cicd-runner-checkout/ex3

jobs:
  site-check:
    runs-on: ubuntu-24.04

    steps:
      - name: Checkout
        uses: actions/checkout@v6

      - name: Show where we are
        run: pwd

      - name: Run site check
        run: ./ci/check-site.sh site

      - name: Script must fail on missing page
        run: |
          if ./ci/check-site.sh no-such-dir; then
            echo "ERROR: 检查脚本面对不存在的目录居然成功了" >&2
            exit 1
          fi
          echo "OK: 检查脚本正确地失败了"
```

为什么这样写：

- `defaults.run.shell: bash`：GitHub 会用 `bash --noprofile --norc -eo pipefail` 执行，带上 pipefail。不写的话是 `bash -e`，管道里前面命令的失败会被吞掉。
- `defaults.run.working-directory`：所有 run 步骤都在 ex3 目录执行，每一步就不用重复写 `cd`（何况 `cd` 本来就不会跨步骤生效）。`Show where we are` 会打印出 `.../day18-cicd-runner-checkout/ex3`，你可以在日志里验证。checkout 是 `uses:` 步骤，不受影响，照样 checkout 到仓库根目录。
- `./ci/check-site.sh site`：依赖 git 里记录的 100755 权限和脚本的 shebang。
- **负向测试（TODO 5）**：`if ./ci/check-site.sh no-such-dir` —— 命令放在 `if` 条件里，失败不会触发 `-e`。如果它居然成功了，说明检查脚本有 bug（比如忘了 `exit 1`），这一步就主动 `exit 1` 让 CI 变红。check.sh 正是这样验证你的：把检查脚本换成一个永远 `exit 0` 的假脚本，你的这一步必须变红。

等价写法（check.sh 也接受）：

```bash
if ! ./ci/check-site.sh no-such-dir; then
  echo "OK: 检查脚本正确地失败了"
else
  echo "ERROR: 检查脚本面对不存在的目录居然成功了" >&2
  exit 1
fi
```

**能跑但不规范的写法：**

- 负向测试写成 `./ci/check-site.sh no-such-dir || true`：永远成功，等于什么都没测。**check.sh 判失败**（假脚本场景下它不会变红）。
- `defaults` 写在 job 里（和 `runs-on:` 对齐）：语法正确、效果一样（只对这个 job 生效），但题目要求写在顶层，**check.sh 判失败**。

---

## 面试题

### Q1：GitHub-hosted runner 和 self-hosted runner 有什么区别？什么时候用 self-hosted？

**答：**

- **GitHub-hosted**：GitHub 提供的临时虚拟机，每个 job 一台全新机器、跑完即销毁。优点是零维护、环境干净、每次一致；缺点是访问不了公司内网、硬件规格固定、私有仓库按分钟计费。
- **Self-hosted**：在自己的服务器/VM/K8s 上装 runner 程序。适合：需要访问内网资源（私有数据库、内部 registry、只能内网访问的 Azure 私有终结点）、需要特殊硬件（GPU、ARM）、构建量大想省钱、或合规要求代码不能出自己的网络。
- **代价/风险**：self-hosted 要自己打补丁、扩容、清理磁盘；默认机器**不会**每次重置，上一次构建留下的文件和凭据可能被下一次读到。**永远不要给公开仓库配 self-hosted runner**——任何人提一个 PR 就能在你的机器上执行任意代码。生产里通常做成「每个 job 用完即毁」的临时 runner（ephemeral runner）。

### Q2：为什么 workflow 第一步几乎总是 `actions/checkout`？它默认拉多少历史？什么时候需要改？

**答：**

- runner 是一台全新的机器，工作区是空的，代码不会自动出现；`actions/checkout` 负责把触发这次运行的那个 commit 拉到 `$GITHUB_WORKSPACE`。
- 默认 `fetch-depth: 1`，只拉 1 个 commit（浅克隆），为了快。
- 需要完整历史时设 `fetch-depth: 0`，典型场景：用 `git describe` / tag 计算版本号、生成 changelog、对比 base 分支找出改动过的文件、某些代码扫描工具需要 blame 信息。
- 加分点：checkout 默认会把 `GITHUB_TOKEN` 存进本地 git 配置，方便后续 `git push`；如果后面的步骤不需要推送，可以设 `persist-credentials: false`，减少凭据暴露面（第 13 课安全加固会讲）。
