# Day 04 参考答案 —— 做完、check.sh 全绿之后再看

> 没做完就打开这个文件 = 今天白练。关掉，回去读报错。

---

## 练习 1：01-first-apply/main.tf

```hcl
terraform {
  required_version = ">= 1.6.0"

  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

resource "local_file" "hello" {
  filename = "${path.module}/hello.txt"
  content  = "Hello, Terraform!\n"
}
```

**为什么这样写：**
- `source = "hashicorp/local"` 写全命名空间。不写 required_providers 其实也能跑（Terraform 会根据 `local_` 前缀自动猜 `hashicorp/local`），但那是**隐式依赖**：版本不受控、代码读者看不出用了什么。生产代码一律显式声明。
- `version = "~> 2.5"`：允许 2.x 的新功能和修复，挡住可能不兼容的 3.0。
- `"${path.module}/hello.txt"`：路径相对于代码所在目录，任何人、任何 CI runner 上都能跑。
- 结尾 `\n`：POSIX 文本文件的定义就是「以换行结尾的若干行」。

**能跑但不规范的捷径：**
- `filename = "hello.txt"`（不加 path.module）：路径相对于**你执行命令时的当前目录**，而不是代码所在目录。在 CI 里用 `-chdir` 或在模块里调用时，文件会生成到意想不到的地方。
- 不写 `version`：今天能跑，哪天 provider 发了 3.0 改了行为，同一份代码在新机器上 init 出不同版本，结果不同。

---

## 练习 2：02-fix-broken/main.tf

```hcl
terraform {
  required_version = ">= 1.6.0"

  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

resource "local_file" "app_conf" {
  filename             = "${path.module}/output/app.conf"
  content              = "env=dev\nport=8080\n"
  file_permission      = "0640"
  directory_permission = "0750"
}
```

**8 处问题逐个对照：**

| # | 原来 | 改成 | 哪一步会报错 |
|---|---|---|---|
| 1 | `source = "hashicorp/locals"` | `"hashicorp/local"` | `init`：registry 里找不到 provider |
| 2 | `resource "local_files"` | `"local_file"` | `validate`：provider 不支持这个资源类型 |
| 3 | `contents = ...` | `content = ...` | `validate`：Unsupported argument |
| 4 | `filename = "/tmp/app.conf"` | `"${path.module}/output/app.conf"` | 不报错！只能靠读需求发现——**最危险的一类错误** |
| 5 | `"env=dev\nport=8080"` | `"env=dev\nport=8080\n"` | 不报错，check.sh 比对内容才发现 |
| 6 | `file_permission = "0777"` | `"0640"` | 不报错。0777 = 任何人可写，配置文件被篡改的口子 |
| 7 | 缺 `directory_permission` | `"0750"` | 不报错。默认 0777，目录对所有人可写 |
| 8 | 缩进乱 | `terraform fmt` | `fmt -check` 失败 |

**这题的真正教训：** 1–3 号错误工具会替你抓，4–7 号错误工具**抓不到**，语法完全正确、apply 也成功，但结果是错的或不安全的。真实工作里危险的永远是后一类——所以 MR 里要认真读 plan 的每一个属性值，不是只看「Plan 成功了没」。

**能跑但不规范的捷径：** 不写权限，依赖默认值。local_file 默认 0777，azurerm 里很多资源的默认值也不是最安全的（比如存储账户早期默认允许公网访问）。**安全相关的参数一律显式写出来**，代码审查的人一眼就能确认。

---

## 练习 3：03-mini-project/main.tf

```hcl
terraform {
  required_version = ">= 1.6.0"

  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

resource "local_file" "readme" {
  filename             = "${path.module}/ops/README.txt"
  content              = "This directory is managed by Terraform. Do not edit by hand.\n"
  file_permission      = "0644"
  directory_permission = "0755"
}

resource "local_file" "owner" {
  filename             = "${path.module}/ops/owner.txt"
  content              = "owner=platform-team\n"
  file_permission      = "0644"
  directory_permission = "0755"
}
```

## 课程根目录 .gitignore

```gitignore
# terraform init 下载的 provider 和模块缓存
.terraform/

# state 及其备份：可能含明文密钥，绝不进 git
*.tfstate
*.tfstate.*

# 崩溃日志：可能含敏感信息
crash.log
```

**为什么这样写：**
- 两个资源都写 `directory_permission`：它们共用 `ops/` 目录，谁先被创建谁决定目录权限。Terraform 对没有依赖关系的资源**并行**创建，顺序不保证——两个都写同样的值，结果才确定。
- `.terraform/` 带结尾斜杠：只匹配**目录**，不会误伤 `.terraform.lock.hcl`。
- `*.tfstate.*` 覆盖 `terraform.tfstate.backup` 和带时间戳的备份。

**漂移实验你应该看到：** 手改 `owner.txt` 后 plan 显示 `local_file.owner will be created` 和 `Plan: 1 to add`，而不是 `~ update`。原因：local_file 的 refresh 发现文件哈希对不上，就把它从 state 里移除，当作「不存在」，于是计划重新创建。不同资源处理漂移的方式不同，Azure 资源通常显示 `~ update in-place`，把被手改的属性改回去。

**能跑但不规范的捷径：**
- `.gitignore` 写 `.terraform*`：一行搞定目录，但把锁文件也吞了。团队成员各自 init 出不同 provider 版本，「我这里能跑」问题从此开始。
- 平时手动练习也用 `apply -auto-approve`：省了打 yes 的两秒，丢掉的是「每次 apply 前读 plan」的肌肉记忆。生产事故大多出在没读 plan 上。

---

## 面试题

### Q1：`terraform init`、`plan`、`apply` 分别做了什么？为什么生产 CI 里推荐 `plan -out=tfplan` 再 `apply tfplan`，而不是直接 `apply -auto-approve`？

**答：**
- `init` 下载 required_providers 里声明的 provider（和模块）到 `.terraform/`，初始化 backend，生成/校验 `.terraform.lock.hcl`。不改任何资源，可重复执行。
- `plan` 读取配置、读取 state、refresh 现实中的资源，计算出「要新建/修改/替换/删除什么」并展示，不做任何改动。
- `apply` 执行变更并更新 state。不带计划文件时会先重新算一次 plan 再让你确认。

直接 `apply -auto-approve` 的问题：apply 时会**重新**计算计划，而从人审完 plan 到 apply 之间，代码或现实可能已经变了（别人合并了 MR、有人在 portal 手改了资源），实际执行的变更就不是被审查过的那份。`plan -out=tfplan` 把计划冻结成文件，`apply tfplan` 只执行这份计划；如果 state 在这期间变了，Terraform 会拒绝执行（报 stale plan）。这保证了「审的就是跑的」。

### Q2：什么是配置漂移（drift）？Terraform 怎么发现它？团队里怎么处理？

**答：** 漂移 = 现实中的资源被绕过 Terraform 修改了（portal 手改、脚本、别的工具），和代码 / state 不一致。

发现：每次 `plan`（以及 `apply`）开始时 Terraform 会 refresh，向 provider 查询每个受管资源的当前真实属性，与配置对比，差异会体现在计划里。也可以定时在 CI 里跑 `terraform plan -detailed-exitcode`，退出码 2 就报警——这就是自动化漂移检测。只看漂移不想改动时可以用 `terraform plan -refresh-only`。

处理：先弄清手改的原因。如果手改是错的（未经审批），直接 apply 把现实拉回代码；如果手改是对的（比如紧急修复），就把这个改动**补进代码**，走 MR，让代码重新成为唯一真相。长期措施是收紧权限，让人在生产环境只有只读权限，所有变更只能通过流水线。
