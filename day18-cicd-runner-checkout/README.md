# Day 18/90 · CI/CD 第 3/15 课 · Runner、checkout 与运行脚本

预计用时：30–45 分钟

---

## 一、为什么要学

你在 Day 6、Day 12 已经写过 workflow，也会用 `on:` 控制什么时候触发。但真正上班时，八成的 CI 报错不是 YAML 写错，而是这三类：

1. **「找不到文件」**——忘了 checkout，runner 上根本没有你的代码；
2. **「Permission denied」**——脚本在你 Mac 上能跑，进了 CI 没有可执行权限；
3. **「明明失败了却显示绿色」**——shell 没开 `pipefail`，管道前半段的错误被吞掉了。

今天把「代码是怎么到 runner 上的、脚本在 runner 上是怎么被执行的」彻底搞清楚。这是你以后排查任何 pipeline（GitHub Actions、GitLab CI、Azure DevOps 都一样）的地基。

---

## 二、知识点详解

### 1. Runner 是什么

**Runner 就是一台替你执行 job 的机器。** GitHub 托管的 runner（GitHub-hosted runner）是一台**临时虚拟机**：

- 每个 job 开始时，GitHub 给你一台**全新的**虚拟机；
- job 结束后这台机器**直接销毁**，上面的文件全部消失；
- 所以：**两个 job 之间不共享任何文件**，下一个 job 拿到的又是一台新机器（job 之间怎么传文件，第 7 课 artifacts 讲）。

还有一种是 **self-hosted runner（自托管 runner）**：你自己的服务器装上 GitHub 的 runner 程序，替你跑 job。公司里需要访问内网、需要特殊硬件时才用。今天只用 GitHub 托管的，公开仓库免费。

用 `runs-on:` 选机器：

```yaml
jobs:
  build:                      # job 的 id，自己起名
    runs-on: ubuntu-24.04     # 要一台 Ubuntu 24.04 的 GitHub 托管 runner
    steps:
      - run: uname -a         # 在这台机器上执行命令，打印内核信息
```

常见标签：`ubuntu-24.04`、`ubuntu-22.04`、`ubuntu-latest`、`windows-2025`、`macos-15`。

**`ubuntu-24.04` 还是 `ubuntu-latest`？** 生产里写死版本号：

- `ubuntu-latest` 是一个「会移动的指针」。GitHub 某天把它从 24.04 指向下一个版本时，你的 pipeline 会在**没有任何人改代码**的情况下突然挂掉，而且很难查；
- 写死 `ubuntu-24.04`，环境是可预期的。要升级时，你提一个 PR 把它改成新版本——升级变成一次**有意识、可回滚**的变更。

本课检查器只接受 `ubuntu-24.04`。

> 标签写错（比如只写 `ubuntu`）会怎样？GitHub 找不到匹配的机器，job 会一直卡在 **Queued（排队中）**，不会报错。actionlint 能提前发现这个问题。

---

### 2. 工作区一开始是空的 → actions/checkout

runner 是一台全新的机器，**上面没有你的代码**。job 开始时只有一个空目录，叫**工作区（workspace）**，路径存在环境变量 `GITHUB_WORKSPACE` 里（大致是 `/home/runner/work/<仓库名>/<仓库名>`），而且每个 `run` 步骤默认就在这个目录里执行。

要把代码弄到工作区里，用官方的 `actions/checkout`：

```yaml
steps:
  - name: Checkout                  # 步骤的显示名，自己起
    uses: actions/checkout@v6       # 调用别人写好的 action；@v6 是它的大版本号
  - name: List files
    run: ls -la                     # 现在工作区里才有你仓库的文件
```

逐行解释：

- `uses:` = **调用一个现成的 action**（别人写好的程序，相当于一个函数）；
- `run:` = **执行你自己写的 shell 命令**；
- 一个 step 里 `uses` 和 `run` 只能二选一；
- `actions/checkout` 指 GitHub 上 `actions` 组织下的 `checkout` 仓库；`@v6` 是版本号。

**为什么是 v6 不是 v4？** 网上大量教程还写着 `@v4`。v4 跑在 Node 20 上，GitHub 已宣布弃用 Node 20，把 runner 切到 Node 24；v5、v6 跑在 Node 24 上。新代码直接用 `@v6`。（把版本钉死到 commit SHA 更安全，第 13 课讲。）本课检查器接受 v5 或 v6，写 v4 会判失败并告诉你原因。

**面试常问：checkout 默认拉多少历史？** 只拉 **1 个 commit**（参数 `fetch-depth: 1`），因为快。如果你的步骤需要完整 git 历史（比如用 `git describe` 算版本号、对比两个 commit 的差异），要这样写：

```yaml
  - uses: actions/checkout@v6
    with:                 # with: 给 action 传参数
      fetch-depth: 0      # 0 = 拉全部历史
```

今天的练习不需要改这个参数，知道就行。

---

### 3. 用 `run:` 执行命令

**单行：**

```yaml
- name: Say hello
  run: echo "hello from CI"
```

**多行：用 `|`**

```yaml
- name: Several commands
  run: |                      # | 表示「下面缩进的每一行原样保留，包括换行」
    echo "第一条"
    echo "第二条"
```

`|` 后面的每一行会被写进一个临时脚本文件，然后用 bash 执行，**和你写一个 .sh 文件效果一样**。

**大坑：忘了写 `|`**

```yaml
- name: Broken
  run:
    echo "第一条"
    echo "第二条"
```

YAML 规定：没有 `|` 的多行文字会被**折叠成一行**（换行变成空格）。上面实际执行的是：

```bash
echo "第一条" echo "第二条"
```

输出是 `第一条 echo 第二条`——**不报错、显示绿色**，但第二条命令根本没执行。actionlint 也查不出来，只能靠你自己记住：**多行命令一定写 `|`**。

**另一个 YAML 坑：冒号+空格。** 没有 `|` 的 run（不管单行还是多行），只要内容里出现「冒号+空格」，YAML 就会把它误认成 `键: 值`：

```yaml
- run: echo "Status: ok"      # ✗ YAML 语法错误，整个 workflow 不会运行
- run: echo "Status is ok"    # ✓ 没有冒号+空格
- run: |                      # ✓ 用 | 之后，里面写什么都按原样当作脚本
    echo "Status: ok"
```

这种错误 actionlint 能查出来（报 `mapping values are not allowed`）。最省心的习惯：**命令里有冒号就用 `run: |`**。

**每个 `run` 步骤是一个新的 shell 进程**

```yaml
- run: cd /tmp
- run: pwd        # 打印的是工作区路径，不是 /tmp！
```

上一步的 `cd`、上一步定义的 shell 变量，到下一步**全部失效**。要在某个目录下执行，用 `working-directory:`：

```yaml
- name: Run in subfolder
  working-directory: day18-cicd-runner-checkout/ex3   # 相对于工作区的路径
  run: ls -la
```

如果整个 workflow 的 `run` 步骤都要在同一个目录、用同一个 shell，用 `defaults:` 统一设置，写在**顶层**（和 `jobs:` 同一级）：

```yaml
defaults:
  run:
    shell: bash                                  # 所有 run 步骤用 bash（原因见下一节）
    working-directory: day18-cicd-runner-checkout/ex3   # 所有 run 步骤在这个目录执行

jobs:
  test:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@v6   # uses 步骤不受 defaults.run 影响
      - run: pwd                    # 打印 .../day18-cicd-runner-checkout/ex3
```

注意：`defaults.run` 只影响 `run:` 步骤，**不影响 `uses:` 步骤**。

---

### 4. shell 与退出码：CI 判断成败的唯一依据

**规则只有一条：step 里的命令退出码是 0 → 成功（绿）；非 0 → 失败（红），后面的步骤全部跳过，job 失败。**

关键细节（面试会问）：在 Linux runner 上，

| 你怎么写 | GitHub 实际执行的命令 | 管道里前面的命令失败会怎样 |
|---|---|---|
| 不写 `shell:` | `bash -e {0}` | **被吞掉**，只看最后一个命令 |
| 写 `shell: bash` | `bash --noprofile --norc -eo pipefail {0}` | 整步失败 ✓ |

`{0}` 就是 GitHub 生成的那个临时脚本文件。区别就在 `pipefail`：

```yaml
- name: Without shell bash
  run: false | echo "still green"    # false 失败了，但管道看最后一个命令 → 绿色
- name: With shell bash
  shell: bash
  run: false | echo "now red"        # pipefail 开着 → 这一步失败
```

`false` 是一个什么都不做、只返回退出码 1 的命令。结论：**生产 workflow 显式写 `shell: bash`**，最省事的做法就是上一节的 `defaults.run.shell: bash`。

**用退出码写判断：`if` 后面放命令**

`if` 不只能放 `[[ ]]`，可以放**任何命令**，它看的是这个命令的退出码：

```bash
if grep -q 'hello' notes.txt; then    # grep 找到 → 退出码 0 → 条件成立
  echo "找到了"
fi

if ! grep -q 'hello' notes.txt; then  # ! 取反：没找到时条件成立
  echo "没找到"
fi
```

- `grep -q` 的 `-q` = quiet，不打印匹配到的行，只用退出码告诉你有没有匹配；
- 放在 `if` 条件里的命令即使失败，也**不会**触发 `set -e` 退出——这正是「我故意测试一个会失败的命令」的标准写法。

练习 3 的「跳一跳」会用到这个：**验证你的检查脚本在该失败的时候确实会失败**。只测「好的情况能通过」的 CI 是不够的。

---

### 5. 运行仓库里的脚本文件：可执行权限

把逻辑写在 `.sh` 文件里、workflow 只负责调用，是生产里的标准做法（脚本可以在本地先跑通，也能被 shellcheck 检查）：

```yaml
- run: ./ci/check-site.sh site
```

`./ci/check-site.sh` 这种写法要求文件**有可执行权限**（x 位）。否则 CI 报：

```
./ci/check-site.sh: Permission denied
Error: Process completed with exit code 126.
```

退出码 **126** = 「找到了文件但没权限执行」。看到 126 就去查权限。

**关键：git 会记录可执行权限。** git 只记两种文件模式：`100644`（普通文件）和 `100755`（可执行文件）。runner checkout 出来的文件，权限取决于**git 里记的模式**，而不是你 Mac 上现在的样子。所以正确流程是：

```bash
chmod +x day18-cicd-runner-checkout/ex3/ci/check-site.sh     # 1. 本地加 x 权限
git add day18-cicd-runner-checkout/ex3/ci/check-site.sh      # 2. 让 git 记下新模式
git ls-files -s day18-cicd-runner-checkout/ex3/ci/check-site.sh   # 3. 确认
```

第 3 步输出开头是 `100755` 就对了；是 `100644` 说明 git 里还是不可执行，CI 会 Permission denied。

（同事用 Windows 时没有 chmod，可以用 `git update-index --chmod=+x <文件>` 直接改 git 里的模式。知道就行。）

也可以写 `run: bash ci/check-site.sh site` 绕开权限问题——能跑，但脚本第一行的 shebang 被无视了，而且别人在本地 `./` 执行时照样会 Permission denied。本课练习要求用 `./` 方式调用，并把权限正确提交。

---

### 6. 错误信息要写到 stderr：`>&2`

每个程序有两个输出通道：

- **stdout（标准输出，编号 1）**：正常结果；
- **stderr（标准错误，编号 2）**：错误和诊断信息。

`echo` 默认写 stdout。在末尾加 `>&2`，就改写到 stderr：

```bash
echo "OK: 一切正常"                 # 写到 stdout
echo "ERROR: 找不到文件" >&2        # 写到 stderr
```

为什么要分开？别人用你的脚本时，可能会把 stdout 交给下一个命令处理（明天 Linux 第 4 课讲管道和重定向），错误信息混在 stdout 里就会污染结果。CI 日志里两者都会显示，所以不影响你看日志。

检查器会验证：**脚本失败时 stdout 必须是空的，错误信息必须在 stderr 里。**

---

### 7. runner 上自带的环境变量

GitHub 在每个 step 里都预先设好一批环境变量，`run` 里直接用：

| 变量 | 含义 | 例子 |
|---|---|---|
| `GITHUB_WORKSPACE` | 工作区路径 | `/home/runner/work/devops-drills/devops-drills` |
| `GITHUB_SHA` | 触发这次运行的 commit | `3f9a1c...` |
| `GITHUB_REF_NAME` | 分支名或 tag 名 | `main` |
| `GITHUB_REPOSITORY` | 仓库全名 | `你的用户名/devops-drills` |
| `RUNNER_OS` | runner 的操作系统 | `Linux` |

```yaml
- run: echo "commit $GITHUB_SHA on $RUNNER_OS"
```

**变量要加双引号**（Shell 第 1 课学过）。`echo $GITHUB_SHA` 不加引号，actionlint 会调用 shellcheck 报 `SC2086`，本课检查器判失败。

你可能在网上看到 `${{ github.sha }}` 这种写法，它是 GitHub 在**执行前做文本替换**；用户可控的值（比如 PR 标题）这样塞进脚本有注入风险。在 `run` 里优先用 `$GITHUB_SHA` 这种环境变量。第 4 课细讲。

**顺带一个会被检查器报的写法（SC2129）：** 往 `GITHUB_STEP_SUMMARY`（job 摘要页）写多行时，连续写好几次 `>> 同一个文件` 会被 shellcheck 报 `SC2129`。正确写法是用 `{ }` 包起来、只重定向一次：

```bash
{
  echo "### 检查结果"
  echo "全部通过"
} >> "$GITHUB_STEP_SUMMARY"
```

今天的练习不要求写这个，自己加着玩的话照这个格式写。

---

### 8. 在 GitHub 上看结果

push 之后：仓库页面 → **Actions** 标签页 → 点左侧 workflow 名字 → 点某次运行 → 点 job → 展开每个 step 看日志。

用命令行也行（你装了 `gh`）：

```bash
gh run list --limit 5              # 最近 5 次运行及状态
gh run view --log-failed           # 选一次运行，只看失败步骤的日志
```

本地 `check.sh` 全过只是第一关；**GitHub 上 3 个 workflow 全绿**才是真正的验收。

---

## 三、今天的练习（3 道）

| 文件 | 类型 | 内容 |
|---|---|---|
| `.github/workflows/day18-ex1-runner.yml` | 填空（4 个 TODO） | 指定 runner、加 checkout、多行 run、打印环境变量 |
| `.github/workflows/day18-ex2-fix.yml` | 改错（4 处 BUG，已标出位置和类型） | runner 标签、步骤顺序、YAML 多行、引号 |
| `day18-cicd-runner-checkout/ex3/ci/check-site.sh` ＋ `.github/workflows/day18-ex3-site-ci.yml` | 小实战（骨架） | 写一个站点检查脚本，并用 workflow 在 CI 上跑它、还要证明它在该失败时会失败 |

每道题的要求都写在文件顶部注释里。**只改 TODO / BUG 标出的地方。**

检查（在仓库根目录执行）：

```bash
bash day18-cicd-runner-checkout/check.sh
```

需要的工具：`actionlint`、`shellcheck`（你都装过；缺了脚本会告诉你 brew 安装命令）。

---

## 四、常见坑

1. **忘了 checkout，或者 checkout 放在了用到代码的步骤后面。** 症状：`ls: cannot access '...': No such file or directory`。checkout 基本上永远是第一步。
2. **多行 `run:` 忘了 `|`。** 不报错、显示绿色，但命令被折成一行，后面的命令没执行。看日志里的输出是不是「粘在一起」了。
3. **以为上一步的 `cd` 在下一步还有效。** 每个 run 都是新 shell。用 `working-directory:` 或 `defaults.run.working-directory`。
4. **本地 `chmod +x` 了但没 `git add`/commit。** CI 上 Permission denied、exit code 126。用 `git ls-files -s <文件>` 看是不是 `100755`。
5. **`defaults:` 缩进错。** 它要么写在顶层（和 `jobs:` 对齐，对整个 workflow 生效），要么写在某个 job 里面（和 `runs-on:` 对齐，只对那个 job 生效）。写在 `steps:` 里是错的，actionlint 会报。

---

做完后：

```bash
git add .
git commit -m "day18 runner checkout scripts"
git push
```

然后去 Actions 页面确认 3 个 day18 workflow 都是绿的。
