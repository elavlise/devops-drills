# Day 24 参考答案（先自己做，check.sh 全绿后再看）

---

## 练习 1：三层 env + 默认变量 + GITHUB_ENV

只列出填空部分：

```yaml
# TODO 1
env:
  APP_NAME: drills-app

jobs:
  show-env:
    runs-on: ubuntu-latest
    # TODO 2
    env:
      STAGE: dev

    steps:
      - name: 读取三层变量
        # TODO 3
        env:
          GREETING: hello

        run: |
          echo "app=$APP_NAME stage=$STAGE greeting=$GREETING"

      - name: 读取 GitHub 自带的默认变量
        run: |
          # TODO 4
          echo "repo=$GITHUB_REPOSITORY"
          echo "sha=$GITHUB_SHA"

      - name: 写入 GITHUB_ENV，传给后面的 step
        run: |
          # TODO 5
          echo "BUILD_ID=build-$GITHUB_RUN_NUMBER" >> "$GITHUB_ENV"

      - name: 读取上一步写入的变量
        run: |
          # TODO 6
          echo "build id is $BUILD_ID"
```

为什么这样写：
- 三个变量各放在「需要它的最小范围」：`APP_NAME` 全局都用，放顶层；`STAGE` 属于这个 job；`GREETING` 只有一个 step 用。
- TODO 4 用默认变量 `$GITHUB_REPOSITORY`、`$GITHUB_SHA`，而不是 `${{ github.repository }}`：运行时读变量，不做文本替换，习惯统一，也不会被检查器的「run 里不许有 `${{ }}`」规则拦下。
- TODO 5 必须 `>>` 追加、`"$GITHUB_ENV"` 加引号。

捷径与代价：
- `echo "BUILD_ID=build-$GITHUB_RUN_NUMBER" >> $GITHUB_ENV`（不加引号）：在 GitHub 上能跑，因为路径里没有空格。但 shellcheck 报 SC2086（info），actionlint 会把它当错误，**check.sh 判失败**。
- `... > "$GITHUB_ENV"`（单个 `>`）：这个练习里能跑，因为前面没有别的 step 写过 GITHUB_ENV。但在真实流水线里会把前面写入的变量全部清掉，是很难排查的 bug。**check.sh 判失败**（要求 `>>`）。
- `echo "repo=${{ github.repository }}"`：能跑，仓库名也不是不可信输入，不会被注入。但 check.sh 强制「run 里不出现 `${{ }}`」，**判失败**。团队规范统一成一条简单规则，比逐个判断「这个字段可不可信」可靠得多。

---

## 练习 2：改错

```yaml
# 错误 1：只需要读代码
permissions:
  contents: read

jobs:
  audit:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      # 错误 2：secret → secrets
      - name: 检查 token 是否配置
        env:
          DEMO_TOKEN: ${{ secrets.DEMO_TOKEN }}
        run: |
          if [[ -n "$DEMO_TOKEN" ]]; then
            echo "DEMO_TOKEN 已配置，长度 ${#DEMO_TOKEN}"
          else
            echo "DEMO_TOKEN 未配置（这也允许）"
          fi

      # 错误 3：secret 先进 env，脚本里读变量
      - name: 模拟调用 API
        env:
          DEMO_TOKEN: ${{ secrets.DEMO_TOKEN }}
        run: |
          echo "准备调用 API，token 长度 ${#DEMO_TOKEN}"

      # 错误 4：不可信输入先进 env
      - name: 打印提交信息
        env:
          COMMIT_MSG: ${{ github.event.head_commit.message }}
        run: |
          echo "本次提交：$COMMIT_MSG"
```

为什么：
- **错误 1**：`write-all` 让 GITHUB_TOKEN 能推代码、删分支、发 release、改 issue。这个 job 只 checkout，`contents: read` 就够。权限给多了平时看不出问题，出事时（某个 action 被投毒）就是全仓库沦陷。
- **错误 2**：上下文名是 `secrets`。写成 `secret` 时 actionlint 报 `undefined variable`。
- **错误 3**：`token="${{ secrets.DEMO_TOKEN }}"` 会让 secret 的明文被写进 runner 上生成的脚本文件里；如果 secret 里有 `"` 或 `$(`，还会破坏脚本甚至执行命令。放进 `env:` 后，secret 只存在于进程环境变量里。每个 step 单独声明自己需要的 secret，而不是放到 job 层让所有 step 都拿到——这也是最小权限。
- **错误 4**：commit message 是提交者随便写的内容。直接拼接时，`"` 可以提前闭合引号，后面跟任意命令。放进 env 后，`"$COMMIT_MSG"` 展开出来的只是文字，不会被再次解析成命令。检查器用 `fix: $(echo HACKED)` 测的就是这个：改对了会原样打印 `$(echo HACKED)`，没改对会打印 `HACKED`（命令被执行了）。

捷径与代价：
- 把错误 3 改成 `token="$DEMO_TOKEN"` 再 `${#token}`：完全正确，只是多了一个变量。check.sh **判通过**。
- 把错误 4 改成 `echo "本次提交：${{ env.COMMIT_MSG }}"`：看着像改了，其实 `${{ env.X }}` 仍然是「先文本替换再交给 shell」，注入问题原样存在。actionlint 不报这个，但 check.sh 的「run 里不许有 `${{ }}`」规则**判失败**。
- 把 `DEMO_TOKEN` 放到 job 层的 `env:`：能跑，check.sh 也找不到两份 step 级映射，**判失败**。代价是这个 job 里所有 step（包括第三方 action）都能读到这个 secret。

---

## 练习 3：最小权限的构建信息流水线

```yaml
permissions:
  contents: read

jobs:
  build-info:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: 计算构建信息
        run: |
          short_sha="${GITHUB_SHA:0:7}"
          build_time="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
          {
            echo "SHORT_SHA=$short_sha"
            echo "BUILD_TIME=$build_time"
          } >> "$GITHUB_ENV"

      - name: 生成 build-info.txt
        run: |
          {
            echo "repo=$GITHUB_REPOSITORY"
            echo "sha=$SHORT_SHA"
            echo "time=$BUILD_TIME"
          } > build-info.txt
          cat build-info.txt

      - name: 用 GITHUB_TOKEN 查询默认分支
        env:
          GH_TOKEN: ${{ secrets.GITHUB_TOKEN }}
        run: |
          gh api "repos/$GITHUB_REPOSITORY" --jq '.default_branch'
```

为什么：
- 三件事（checkout、写文件、读 API）都只需要读，所以整个 workflow 只给 `contents: read`。
- 短 SHA 和构建时间在一个 step 里算出来，通过 GITHUB_ENV 传给后面；**同一次运行内所有 step 看到的时间一致**。如果每个 step 各自调用 `date`，时间就会不一样。
- `{ ...; } > build-info.txt`：一次性生成文件，三行 echo 只打开文件一次。用 `>` 而不是 `>>`：这是「生成新文件」，如果文件已经存在（比如被提交进了仓库），`>>` 会把内容接在后面，`>` 保证结果干净。
- `GH_TOKEN` 只给需要调 API 的那一个 step。
- 仓库名用 `$GITHUB_REPOSITORY`，这个 workflow 复制到任何仓库都能直接用。

捷径与代价：
- 三行 `echo ... >> build-info.txt`：能跑，但 shellcheck 报 **SC2129**（style），actionlint 当错误，**check.sh 判失败**；也不满足题目「用 `{ }` 一次性写入」的要求。
- 两行 `echo ... >> "$GITHUB_ENV"`（不分组）：只有 2 次重定向，**不触发** SC2129，check.sh **判通过**。写 3 个以上变量时就会被报，所以一开始就分组更好。
- `gh api repos/elav/devops-drills ...`（写死仓库名）：在你自己的仓库能跑，fork 或改名后就错了。check.sh **判失败**。
- 不写 `permissions:`：在新仓库里默认也是只读，能跑。但权限取决于仓库/组织设置，代码里看不出来，审计时说不清楚。check.sh **判失败**。
- `GH_TOKEN: ${{ github.token }}`：和 `secrets.GITHUB_TOKEN` 完全等价，check.sh **判通过**。

---

## 面试题

### Q1：GitHub Actions 里怎么安全地使用 secrets？列出你会注意的几点。

参考答案：
1. **存放**：放在仓库/组织/environment 的 Secrets 里，不写进代码和 workflow 文件。非机密的配置用 Variables（`vars`），不要混放。
2. **传递**：只在需要它的 step 的 `env:` 里引用（`X: ${{ secrets.X }}`），脚本里用 `"$X"` 读；不直接把 `${{ secrets.X }}` 写进 `run:` 脚本。
3. **输出**：永远不 echo secret。GitHub 会把日志里出现的原值替换成 `***`，但变形后的值（base64、截取）不会被遮住。
4. **范围**：来自 fork 的 PR 拿不到 secrets，这是刻意的设计；不要为了「让 fork PR 也能跑」去用 `pull_request_target` 并 checkout PR 的代码——那等于把 secret 交给陌生人的代码。
5. **更进一步**：登录云服务时能用 OIDC（`id-token: write` + 云端信任配置）就不用长期密钥，根本没有 secret 可泄露；必须用长期密钥时要定期轮换。

### Q2：什么是 GITHUB_TOKEN？你怎么控制它的权限？为什么要这样做？

参考答案：
- GITHUB_TOKEN 是 GitHub 在每次 workflow 运行时自动生成的临时 token，只对当前仓库有效，job 结束就失效。用 `${{ secrets.GITHUB_TOKEN }}` 或 `${{ github.token }}` 获取，checkout 等 action 会自动使用它。
- 权限用 `permissions:` 控制，可以写在 workflow 顶层，也可以写在 job 层（job 层覆盖顶层）。一旦写了 `permissions:`，没列出的权限全部是 `none`。我的做法是：顶层默认 `contents: read`，哪个 job 需要写（比如 `pull-requests: write` 回评论、`packages: write` 推镜像），就只在那个 job 里加上。同时把仓库/组织设置里的默认权限设为只读。
- 原因是**最小权限原则**：流水线里会跑第三方 action 和依赖包，任何一个被投毒，它拿到的就是这个 token。token 只有读权限时，损失最多是代码被读（公开仓库本来就公开）；如果是 `write-all`，攻击者可以往主分支推代码、发布恶意 release，影响所有下游用户。
