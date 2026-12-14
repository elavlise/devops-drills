# Day 12 参考答案（做完、check.sh 全绿之后再看）

---

## 练习 1：`.github/workflows/day12-ex1-push-filter.yml`

```yaml
name: day12-ex1-push-filter

on:
  push:
    branches:
      - main
    paths:
      - 'day12-cicd-triggers/site/**'
      - '.github/workflows/day12-ex1-push-filter.yml'
  workflow_dispatch:

permissions:
  contents: read

jobs:
  show:
    runs-on: ubuntu-latest
    timeout-minutes: 5
    steps:
      - name: 显示是谁触发了我
        env:
          EVENT_NAME: ${{ github.event_name }}
          BRANCH: ${{ github.ref_name }}
        run: |
          echo "触发事件: ${EVENT_NAME}"
          echo "分支: ${BRANCH}"
```

为什么这样写：
- `branches` 和 `paths` 同时写，是「并且」：推到 main **并且**改了网站或 workflow 本身，才运行。
- `site/**` 用双星，`site/css/a.css` 这种子目录文件也能匹配；写成 `site/*` 只匹配 site 下第一层。
- workflow 文件自己必须放进 paths，否则改 workflow 不会触发自己，没法验证改动。
- `workflow_dispatch:` 后面留空就是「允许手动触发、没有输入」，要和 `push:` 同一层缩进。缩进多两格就变成了 push 下面的一个「过滤器」，actionlint 会报未知的 key。
- `BRANCH` 用 `github.ref_name`（`main`），而不是 `github.ref`（`refs/heads/main`），打印给人看时短名更清楚。

能跑但不规范的写法：
- **只写 branches 不写 paths**：能跑，但改任何一课的任何文件都触发，monorepo 里就是浪费。check.sh 判失败。
- **`branches: main`（字符串而不是列表）**：GitHub 能接受，check.sh 也接受；但统一用列表，以后加第二个分支时不用改结构。
- **用 `paths-ignore` 列出所有「不关心的目录」**：理论上能达到类似效果，但每新加一课就要回来改这个列表，迟早漏。「白名单（paths）」比「黑名单（paths-ignore）」安全。check.sh 判失败（题目要求 paths）。

---

## 练习 2：`.github/workflows/day12-ex2-pr-check.yml`

```yaml
name: day12-ex2-pr-check

on:
  pull_request:
    types: [opened, synchronize, reopened]
    branches: [main]
    paths:
      - 'day12-cicd-triggers/**'
      - '.github/workflows/day12-ex2-pr-check.yml'
      - '!day12-cicd-triggers/**/*.md'

permissions:
  contents: read

jobs:
  pr-info:
    runs-on: ubuntu-latest
    timeout-minutes: 5
    steps:
      - name: 打印 PR 信息
        env:
          BASE_REF: ${{ github.base_ref }}
          PR_TITLE: ${{ github.event.pull_request.title }}
        run: |
          echo "PR 标题: ${PR_TITLE}"
          echo "目标分支: ${BASE_REF}"
```

四处改动：
1. **BUG 1** `pull_requests` → `pull_request`。actionlint 报 unknown Webhook event。GitHub 上这种 workflow 会显示为无效，完全不运行，也不会主动通知你——所以 CI 里一定要跑 actionlint（CI/CD 第 8 课会把它放进流水线）。
2. **BUG 2** `types` 补全为 `[opened, synchronize, reopened]`，或者**直接删掉 `types` 这一行**（默认值就是这三个）。两种都对，删掉更简洁、更不容易出错；写出来的好处是读的人一眼就知道触发时机。
3. **BUG 3** 删掉 `paths-ignore`，在 paths 末尾加 `'!day12-cicd-triggers/**/*.md'`。必须在 `'day12-cicd-triggers/**'` **之后**，否则会被它重新包含回来。必须加单引号，否则 YAML 把 `!` 当标签。
4. **BUG 4** PR 标题通过 `env` 传入，脚本里用 `"${PR_TITLE}"`。这是 GitHub 官方安全指南里排第一的问题。

捷径及代价：
- **只删 paths-ignore、不加 `!` 规则**：actionlint 不报了，但只改文档也会触发 CI，没满足需求。check.sh 判失败。
- **保留 paths-ignore、删掉 paths**：意思变成「整个仓库除了 day12 下的 .md，改什么都触发」，范围反而变大。check.sh 判失败。
- **把 `${{ github.event.pull_request.title }}` 用单引号包起来再写进 run**：看起来「安全了」，其实没有——标题里写一个单引号就能闭合它。actionlint 照样报，check.sh 照样判失败。只有 env 才是正解。

---

## 练习 3：`.github/workflows/day12-ex3-manual-deploy.yml`

```yaml
name: day12-ex3-manual-deploy

on:
  workflow_dispatch:
    inputs:
      target_env:
        description: '部署到哪个环境'
        type: choice
        required: true
        default: dev
        options:
          - dev
          - staging
          - prod
      dry_run:
        description: '只演练、不真正部署'
        type: boolean
        default: true
      version:
        description: '要部署的版本号，例如 v1.2.0'
        type: string
        required: true

permissions:
  contents: read

jobs:
  deploy:
    runs-on: ubuntu-latest
    timeout-minutes: 5
    steps:
      - name: 执行部署（模拟）
        env:
          DEPLOY_ENV: ${{ inputs.target_env }}
          DRY_RUN: ${{ inputs.dry_run }}
          VERSION: ${{ inputs.version }}
        run: |
          echo "环境: ${DEPLOY_ENV}  版本: ${VERSION}  演练: ${DRY_RUN}"

          if [[ "${DEPLOY_ENV}" == "prod" && "${VERSION}" != v* ]]; then
            echo "::error::prod 只接受 v 开头的正式版本号，收到: ${VERSION}"
            exit 1
          fi

          if [[ "${DRY_RUN}" == "true" ]]; then
            echo "DRY RUN: 将部署 ${VERSION} 到 ${DEPLOY_ENV}（演练，未执行）"
          else
            echo "DEPLOY ${VERSION} to ${DEPLOY_ENV}"
          fi
```

为什么这样写：
- `target_env` 用 `choice` 而不是 `string`：下拉框让人**不可能**填错成 `prd`、`Prod`。能用选项约束的就不要让人自由输入。
- `dry_run` 默认 `true`：最危险的操作，默认值应该是最安全的那个。真要部署，必须有人主动取消勾选。这是生产环境里很常见的设计。
- `version` 必填：部署哪个版本必须说清楚，不允许「默认最新」这种含糊的操作。
- 三个输入都走 env：输入框里可以写任何东西，和 PR 标题一样不可信。
- 布尔值进入 env 后变成字符串 `"true"` / `"false"`，所以脚本里比较 `== "true"`。
- **安全闸放在 dry_run 判断之前**：演练也要拦。理由是演练的目的就是提前暴露问题，如果演练放行、正式部署才拦，演练就失去了意义。
- `v*` 不加引号才是模式匹配。

捷径及代价：
- **在 run 里直接写 `${{ inputs.version }}`**：能跑，但有注入风险（输入 `v1"; rm -rf ~; echo "` 试试看会发生什么——别真试）。actionlint 不会报这个（它只认 `github.event.*` 里那些已知不可信的字段），**但 check.sh 会判失败**。
- **用 `github.event.inputs.dry_run`**：在 env 里效果一样（都是字符串 `"true"`），但到了 job/step 的 `if:` 条件里（后面的课会讲），它是字符串，`if: github.event.inputs.dry_run` 中字符串 `'false'` 也是真值，会出 bug。统一用 `inputs.*`。check.sh 判失败。
- **把 `!= v*` 写成 `!= "v*"`**：语法没错、shellcheck 也不报，但 `v1.2.0` 也会被拒。check.sh 判失败，并会提示你这个原因。
- **用 `[[ ... ]] && [[ ... ]]` 两组方括号**：完全正确，check.sh 也通过。一组 `[[ A && B ]]` 和两组 `[[ A ]] && [[ B ]]` 效果相同，选你觉得清楚的。

---

## 面试题

### 面试题 1：在 monorepo 里，怎样让 CI 只在相关代码变化时运行？有什么要注意的？

参考回答：
- 用 `on.push.paths` / `on.pull_request.paths` 只匹配相关目录，例如 `'services/api/**'`；同时把 workflow 文件自己也列进去，保证修改 CI 配置时能触发验证。
- 要「包含某目录但排除文档」，用 `paths` 加 `'!xxx/**/*.md'`，不能同时写 `paths` 和 `paths-ignore`；`!` 规则要写在被排除的正向模式之后。
- **一个面试加分点**：如果这个 workflow 在分支保护里被设成了 **required status check（必需检查）**，而某个 PR 因为 paths 不匹配被跳过了，这个检查就永远不会上报状态，PR 会卡在「Expected — Waiting for status to be reported」无法合并。常见解法：不用 paths 过滤，改成 workflow 总是运行，在 job 里自己判断改动的文件，没有相关改动就直接成功退出（具体做法后面的课会用到）。
- 再加一句代价意识：paths 过滤省的是 runner 分钟数和排队时间，项目越大越重要。

### 面试题 2：什么是 GitHub Actions 的脚本注入？怎么防？`pull_request` 和 `pull_request_target` 有什么区别？

参考回答：
- `${{ }}` 是在 shell 运行**之前**做文本替换。如果把外部可控的数据（PR 标题、PR 正文、issue 评论、分支名 `github.head_ref`、手动输入）直接写进 `run:`，攻击者构造带引号和分号的文本，就能在 runner 上执行任意命令，进而偷走 `GITHUB_TOKEN` 或 secrets。
- 防御：外部数据一律先放进 `env:`，脚本里用 `"${VAR}"` 引用；用 actionlint 在 CI 里自动检查；`permissions:` 把 `GITHUB_TOKEN` 降到最小权限（CI/CD 第 4 课）。
- `pull_request`：在 PR 的合并结果上运行；来自 fork 的 PR 拿不到 secrets，token 只读——默认安全。
- `pull_request_target`：在**目标仓库**的上下文运行，能拿到 secrets 和写权限。它本身是为了「给外部 PR 自动打标签」这类不碰 PR 代码的场景设计的；如果在里面 checkout 并运行 PR 的代码，就等于把 secrets 交给任何能开 PR 的人。没有明确理由就不要用。
