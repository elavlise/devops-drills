# Day 04/90 · Terraform 第 1/15 课 · IaC 概念与 init / plan / apply / destroy

预计用时：30–45 分钟（首次安装 Terraform 另加 5 分钟）

---

## 0. 课前准备（只做一次）

```bash
# 必须用 HashiCorp 官方 tap。homebrew-core 里的 terraform 因为许可证变更停在 1.5.7，太旧。
brew tap hashicorp/tap
brew install hashicorp/tap/terraform

terraform version          # 要求 >= 1.6.0
```

Zed 里装 **Terraform** 扩展（命令面板 → `zed: extensions` → 搜 terraform），获得 HCL 语法高亮和补全。

---

## 1. 为什么要学

你现在的工作里，Azure Policy 已经不能在 portal 上点了：改策略 = 改仓库里的 `.tf` 文件 → 提 merge request → CI 跑 `terraform plan` 给人审 → 合并后 CI 跑 `terraform apply`。如果你看不懂 plan 输出里的 `+`、`~`、`-/+`，你就没法判断一个 MR 会不会把生产环境的 50 个订阅的策略删掉重建。今天这课是所有 Terraform 工作的地基：**写声明 → 看计划 → 执行 → 销毁**，以及 Terraform 怎么知道「现实」和「代码」不一致。

---

## 2. 知识点详解

### 2.1 IaC 是什么：声明式 vs 命令式

**命令式**（Imperative）= 告诉机器「怎么做」，一步一步：

```bash
mkdir -p ops
echo "owner=platform-team" > ops/owner.txt
chmod 644 ops/owner.txt
```

这段脚本跑第二次没问题，但如果有人把 `owner.txt` 删了、改了、权限改成 777 了，脚本不知道，也不会报告。你只能「再跑一遍，祈祷结果对」。

**声明式**（Declarative）= 告诉机器「我要的最终状态是什么」，怎么达到由工具自己算：

```hcl
resource "local_file" "owner" {
  filename        = "${path.module}/ops/owner.txt"
  content         = "owner=platform-team\n"
  file_permission = "0644"
}
```

Terraform 每次都会：①读你的代码（期望状态）②查现实（实际状态）③算出差异 ④只做必要的改动。这带来两个关键性质：

- **幂等**（idempotent）：同一份代码 apply 一百次，结果和 apply 一次一样。第二次 apply 什么都不做。
- **可审查**：动手之前先给你看「我打算做什么」（plan），人可以在 MR 里审。

**IaC（Infrastructure as Code）** = 把基础设施写成代码，放进 git，走 code review，走 CI。好处：可复现、可审计（谁在什么时候改了什么，git log 一目了然）、可回滚。

### 2.2 一个最小的 Terraform 项目长什么样

一个目录 = 一个 Terraform 项目（专业叫法：**root module**）。Terraform 会读取这个目录下**所有** `.tf` 文件（不递归子目录），合在一起当成一份配置。文件名随便起，惯例是 `main.tf`。

```hcl
# main.tf
terraform {                                  # ① 设置块：对 Terraform 本身的要求
  required_version = ">= 1.6.0"              #    Terraform CLI 版本必须 >= 1.6.0

  required_providers {                       # ② 本项目要用哪些 provider
    local = {                                #    本地名字叫 local
      source  = "hashicorp/local"            #    从 registry 的 hashicorp/local 下载
      version = "~> 2.5"                     #    版本 >= 2.5.0 且 < 3.0.0
    }
  }
}

resource "local_file" "hello" {              # ③ 资源块：资源类型 "local_file"，资源名 "hello"
  filename = "${path.module}/hello.txt"      #    参数：文件路径
  content  = "Hello, Terraform!\n"           #    参数：文件内容
}
```

逐个解释：

**① terraform 块**：`required_version` 防止同事用太旧的 Terraform 跑你的代码（旧版本可能不认识新语法，或者把 state 写坏）。

**② provider**：Terraform 本身什么资源都不会建。它靠 **provider**（插件）去跟具体平台打交道：`azurerm` 管 Azure，`aws` 管 AWS，`local` 管本机文件。`source` 是插件在 Terraform Registry 上的地址，格式 `命名空间/名字`。`version` 是版本约束：

| 写法 | 含义 |
|---|---|
| `"~> 2.5"` | >= 2.5.0 且 < 3.0.0（允许小版本升级，不允许大版本） |
| `"~> 2.5.1"` | >= 2.5.1 且 < 2.6.0（只允许补丁升级） |
| `">= 2.0"` | 2.0 以上都行——包括未来不兼容的 3.x，**生产不要这样写** |

**③ resource 块**：语法固定为 `resource "<资源类型>" "<资源名>" { 参数 = 值 }`。

- 资源类型 `local_file`：前缀 `local_` 告诉 Terraform 这个资源归 `local` provider 管。
- 资源名 `hello`：你自己起的，只在 Terraform 内部用。在代码里引用它写 `local_file.hello`。同一类型下资源名不能重复。
- 参数：`参数名 = 值`，等号两边一个空格（`terraform fmt` 会自动对齐）。字符串用**双引号**，`\n` 表示换行。

**path.module**：当前 `.tf` 文件所在目录。`"${path.module}/hello.txt"` 里的 `${...}` 叫**字符串插值**，把表达式的值塞进字符串里。为什么不写 `/Users/你/devops-drills/.../hello.txt`？因为同事的电脑、CI runner 上路径都不一样。**配置里出现绝对路径 = 只能在你一台电脑上跑**。

**local_file 的权限默认值是 0777**（provider 的默认值，再被 umask 削掉一部分）。生产代码里**显式写出** `file_permission` 和 `directory_permission`，不要依赖默认值：

```hcl
resource "local_file" "app_conf" {
  filename             = "${path.module}/output/app.conf"
  content              = "env=dev\n"
  file_permission      = "0640"   # 字符串！八进制权限，和 chmod 0640 一个意思
  directory_permission = "0750"   # 如果 output/ 目录不存在，Terraform 用这个权限创建它
}
```

多行内容可以用 **heredoc**（下一课会细讲，今天会认就行）：

```hcl
  content = <<-EOT
    env=dev
    port=8080
  EOT
```

`<<-EOT` 的 `-` 表示去掉每行公共的前导缩进；heredoc 末尾自带换行。

### 2.3 四条核心命令

在 `.tf` 所在目录里执行（或者用 `terraform -chdir=目录 <命令>` 在别处执行）。

#### `terraform init` —— 初始化（每个项目第一次、改了 provider 之后）

做两件事：
1. 根据 `required_providers` 下载 provider 插件到 **`.terraform/`** 目录（几十 MB 的二进制，**不进 git**）。
2. 生成 **`.terraform.lock.hcl`**：记录这次选中的 provider 精确版本和哈希校验值。**这个文件要提交进 git**——这样团队所有人、CI 用的都是同一个版本，不会出现「我这能跑，CI 上不能跑」。

init 是安全的，跑多少遍都不会改任何资源。

#### `terraform plan` —— 预演（只看不动）

Terraform 对比三样东西：你的代码、state 文件里的记录、现实世界，然后打印计划：

```
  # local_file.hello will be created
  + resource "local_file" "hello" {
      + content              = <<-EOT
            Hello, Terraform!
        EOT
      + filename             = "./hello.txt"
      + file_permission      = "0777"
      + id                   = (known after apply)
      ...
    }

Plan: 1 to add, 0 to change, 0 to destroy.
```

符号必须背下来：

| 符号 | 含义 | 风险 |
|---|---|---|
| `+` | create，新建 | 低 |
| `~` | update in-place，原地修改 | 中 |
| `-/+` | replace，先删后建（某些参数改了不能原地改） | **高**——对数据库、存储账户意味着数据没了 |
| `-` | destroy，删除 | **高** |

`(known after apply)` = 这个值要等真的创建完才知道（比如 Azure 资源 ID）。

**local_file 的特点**：它所有参数都不能原地改，所以你改了 `content`，plan 会显示 `-/+`（删掉重建文件）。这是 provider 决定的，不同资源不一样——**每次都要读 plan，不要猜**。

`plan -detailed-exitcode` 让退出码带信息：`0` = 没变化，`1` = 出错，`2` = 有变化。CI 里用它做「漂移检测」。

#### `terraform apply` —— 执行

默认会先重新算一遍 plan，打印出来，问你 `Enter a value:`，**只有输入完整的 `yes`** 才会执行。执行完写 state。

`-auto-approve` 跳过确认。今天的 check.sh 里用了它（因为是自动化测试的一次性临时目录）。你手动练习时**不要用**，养成每次读 plan 再输入 yes 的习惯。生产 CI 的正确做法是 `plan -out=tfplan` 存下计划文件，人审过后 `apply tfplan`，保证执行的就是审过的那份计划（第 10 课细讲）。

#### `terraform destroy` —— 销毁

删掉这个项目管理的**所有**资源（只删 state 里记录的，不碰别的）。同样会先给计划、要 `yes`。本质上等于 `terraform apply -destroy`。

### 2.4 state：Terraform 的「记账本」（第 5 课深讲，今天先认识）

apply 之后目录里会出现 **`terraform.tfstate`**（一个 JSON 文件）。它记录：「代码里的 `local_file.hello` 对应现实中的哪个东西，上次是什么样」。

为什么需要它？现实中可能有 1000 个文件 / 1000 个 Azure 资源，Terraform 要靠这本账知道哪些是**它**管的。没有 state，Terraform 就不知道该更新谁、该删谁。

三条铁律（今天先记住，后面会讲为什么）：
1. **不进 git**——state 里可能有密码、密钥的明文。
2. **不手改**——要改用 `terraform state` 子命令。
3. 团队协作时放在远程 backend（Azure Storage、S3），带锁（第 13 课）。

### 2.5 漂移（drift）：有人背着 Terraform 改了东西

```bash
terraform apply                         # 生成 ops/owner.txt
echo "owner=hacker" > ops/owner.txt     # 有人手改
terraform plan
```

plan 时 Terraform 会先 **refresh**：去现实里读一遍。`local_file` 的做法是：算文件内容的哈希，和 state 里记的对比；对不上（或文件被删了），就认为这个资源「不存在了」，于是 plan 显示：

```
  # local_file.owner will be created
Plan: 1 to add, 0 to change, 0 to destroy.
```

再 `apply` 一次，文件被改回代码里写的样子。**这就是 IaC 的核心价值：代码是唯一的真相，现实偏离了，下次 plan 一定能发现。** 你工作里 portal 上被人手改的 Azure Policy，就是这样在 MR 的 plan 里冒出来的。

### 2.6 两个顺手工具

```bash
terraform fmt        # 把当前目录的 .tf 文件格式化成官方标准（对齐等号、缩进 2 空格）
terraform fmt -check # 只检查不修改；不合格退出码非 0 —— CI 里用这个
terraform validate   # 检查语法和引用是否正确（类型名、属性名、括号）。要求先 init
```

### 2.7 今天会出现的文件，哪些进 git

| 文件 | 是什么 | 进 git？ |
|---|---|---|
| `*.tf` | 你写的代码 | ✅ |
| `.terraform.lock.hcl` | provider 版本锁 | ✅ 必须 |
| `.terraform/` | 下载的 provider 二进制 | ❌ |
| `terraform.tfstate`、`terraform.tfstate.backup` | state 及其备份 | ❌ 绝不 |
| `crash.log` | Terraform 崩溃日志 | ❌ |

---

## 3. 今天的练习

| 题 | 目录 | 内容 |
|---|---|---|
| 1 | `01-first-apply/` | 补全 provider 声明和第一个 `local_file`，走完 init → plan → apply → plan → destroy |
| 2 | `02-fix-broken/` | 修一份藏了 8 处错误的配置（读报错信息定位问题） |
| 3 | `03-mini-project/` + 课程根目录 `.gitignore` | 从零写 ops 目录配置，亲手制造漂移再修复；写正确的 `.gitignore` |

规则（和 rustlings 一样）：
- 每个文件第一行有 `# I AM NOT DONE`，做完**删掉这一行**才会被判卷。
- 题目要求写在每个文件的注释里，先读完再动手。
- 自己手写，不要复制 README 里的例子整段粘贴——敲一遍才能记住语法。

运行检查（在本课目录里）：

```bash
chmod +x check.sh      # 第一次需要
./check.sh             # 检查全部
./check.sh 2           # 只检查第 2 题
```

check.sh 会把你的 `.tf` 复制到临时目录真实执行 init/plan/apply/destroy，**需要联网**（第一次下载 local provider）。它不会在你的练习目录留下任何文件。

---

## 4. 常见坑

1. **用 Homebrew 默认源装了 1.5.7。** `brew install terraform` 装到的是 homebrew-core 里冻结的旧版。必须 `brew install hashicorp/tap/terraform`。用 `terraform version` 确认。
2. **跳过 `init` 直接 `plan`。** 报错 `Inconsistent dependency lock file` 或 `Missing required provider`。新项目、改了 `required_providers` 之后都要先 `terraform init`。
3. **把 `.terraform.lock.hcl` 加进 .gitignore。** 很多人写一行 `.terraform*` 图省事，结果锁文件被忽略，团队每个人装到的 provider 版本不一样，迟早出事。正确写法是 `.terraform/`（带斜杠，只匹配目录）。
4. **在 plan 里看到 `-/+` 不当回事。** 对本地文件无所谓，对 Azure 上的数据库、存储账户、Key Vault 是「删掉再建」= 数据丢失。看到 `-/+` 和 `-` 必须停下来问为什么。
5. **字符串结尾的换行。** `"port=8080"` 和 `"port=8080\n"` 是两个不同的文件：Linux 工具（`wc -l`、`cat` 多个文件、很多配置解析器）都假设文本文件以换行结尾。用 `cat -e 文件` 看：每行末尾有 `$` 才说明有换行。
