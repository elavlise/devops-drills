# Day 22 参考答案 · Terraform outputs 与 locals

> 先自己做，check.sh 跑过或者实在卡住 20 分钟以上再看。

---

## 练习 1：locals 拼名字 + output

改完后的相关部分：

```hcl
locals {
  name_prefix = "${var.app_name}-${var.env}"
}

resource "terraform_data" "app" {
  input = local.name_prefix
}

output "name_prefix" {
  description = "应用名加环境后缀，用作所有资源的命名前缀"
  value       = local.name_prefix
}

output "app_id" {
  description = "terraform_data.app 的唯一 ID"
  value       = terraform_data.app.id
}
```

为什么这样写：

- `"${var.app_name}-${var.env}"`：两个变量用插值拼起来，中间的 `-` 是字面量。换环境（`-var env=prod`）结果自动变成 `billing-prod`。
- output 引用 `local.name_prefix` 而不是再拼一遍：同一个值只在一个地方定义。
- `value       =` 前面的空格是 `terraform fmt` 对齐出来的，不用手敲。

**捷径写法及代价：**

- `name_prefix = "billing-dev"`（写死）：默认运行能出对的结果，但 check.sh 用 `-var env=prod` 再跑时会得到 `billing-dev` 而不是 `billing-prod`，**判失败**。真实项目里这就是「dev 的名字跑到 prod 去了」的事故。
- output 不写 description：Terraform 本身不报错，能跑；但 check.sh 会**判失败**，因为生产代码里没有说明的 output，别人接手只能去读代码猜。

---

## 练习 2：改错

4 处改法：

```hcl
# BUG 1：local → locals（定义块是复数）
locals {
  name_prefix = "${var.app_name}-${var.env}"
  db_user     = "app"
  db_host     = "db.internal"
}

resource "terraform_data" "app" {
  # BUG 2：locals.name_prefix → local.name_prefix（引用是单数）
  input = local.name_prefix
}

output "app_id" {
  description = "terraform_data 资源的 ID"
  # BUG 3：application → app（资源块的名字叫 app）
  value = terraform_data.app.id
}

output "db_connection" {
  description = "数据库连接串（含密码）"
  value       = "postgres://${local.db_user}:${var.db_password}@${local.db_host}:5432/${var.app_name}"
  # BUG 4：加上这一行
  sensitive = true
}
```

（`sensitive = true` 放在 value 下面紧挨着的话，fmt 会把它对齐成 `sensitive   = true`，跑一下 fmt 就好。）

每个 bug 的报错长这样，下次看到就知道是什么：

- BUG 1：`Blocks of type "local" are not expected here. Did you mean "locals"?`
- BUG 2：`A managed resource "locals" "name_prefix" has not been declared`——Terraform 把 `locals.xxx` 理解成了「一个类型叫 locals 的资源」。
- BUG 3：`A managed resource "terraform_data" "application" has not been declared`——资源名对不上。
- BUG 4：`Output refers to sensitive values`——用到了敏感变量的 output 必须显式标 sensitive。

**捷径写法及代价：**

- 用 `value = nonsensitive("postgres://...")` 去掉敏感标记：Terraform 允许，能跑通，但效果是**密码明文打印在每次 apply 的输出和 CI 日志里**。check.sh 检测到 `nonsensitive` **直接判失败**。`nonsensitive()` 只应该用在「你确认这个值其实不敏感」的场景（比如对密码取了哈希）。
- 把 `variable "db_password"` 的 `sensitive = true` 删掉：也能跑通（check.sh 会因为 `terraform output` 里不再显示 `<sensitive>` 而**判失败**），而且密码会出现在 plan 输出里，等于把问题藏起来而不是解决。
- 给 db_password 写个 `default = "practice-only"`：能跑，但密码进了代码、进了 git 历史，删都删不干净。真实做法就是 `TF_VAR_db_password` 环境变量（或 CI secret 注入）。

---

## 练习 3：用 locals 生成配置文件

```hcl
locals {
  log_levels = {
    dev  = "debug"
    prod = "warn"
  }

  name_prefix     = "${var.app_name}-${var.env}"
  log_level       = local.log_levels[var.env]
  config_filename = "${path.module}/${local.name_prefix}.env"
  config_content  = "APP_NAME=${local.name_prefix}\nPORT=${var.port}\nLOG_LEVEL=${local.log_level}\n"
}

resource "local_file" "config" {
  filename        = local.config_filename
  content         = local.config_content
  file_permission = "0644"
}

output "config_path" {
  description = "生成的配置文件路径"
  value       = local_file.config.filename
}

output "config_id" {
  description = "配置文件内容的 SHA1，内容一变它就变"
  value       = local_file.config.id
}

output "log_level" {
  description = "当前环境使用的日志级别"
  value       = local.log_level
}
```

为什么这样写：

- `log_level = local.log_levels[var.env]`：按环境查表。要加一个 `staging` 环境，只需要在表里加一行，不用改任何逻辑。
- `config_filename` 复用 `local.name_prefix`，`config_content` 的 APP_NAME 也复用它：文件名和文件里的应用名永远一致，不可能出现「文件叫 orders-dev.env 里面写着 orders-prod」。
- `"${var.port}"`：port 是 number 类型，放进 `${}` 插值会自动转成字符串 `8080`。
- `\n` 是换行符，最后一行也要有：Linux 上文本文件以换行结尾是规范，很多工具（比如 `wc -l`、`cat` 拼接多个文件）依赖它。
- `file_permission = "0644"`：最小权限，配置文件不需要执行权限，也不该让别人写。
- `env` 从 `dev` 改成 `prod` 时，`filename` 变了，`local_file` 会**先删旧文件 orders-dev.env 再建 orders-prod.env**（plan 里显示 `-/+ must be replaced`）。这是 Terraform 声明式的体现：你描述的是「现在应该有哪个文件」，它负责把现实改成那样。

**捷径写法及代价：**

- 在 `config_filename` 里重新写一遍 `"${path.module}/${var.app_name}-${var.env}.env"`：能生成正确的文件，但 `local.name_prefix` 只被用了 1 次，check.sh **判失败**——今天这课练的就是「拼一次、到处用」。
- 用 heredoc（`<<-EOT ... EOT`）写多行内容：其实是生产里写多行文本更易读的方式，完全正确，check.sh 也会**判通过**（只要内容一字不差）。今天没讲是为了少一个新语法，后面课会用到。
- 不写 `file_permission`：能跑，check.sh **判失败**；文件权限是 0777，任何用户都能改你的配置。

---

## 面试题

### 面试题 1：Terraform 里 variable、local、output 有什么区别？各自什么时候用？

参考回答：

- **variable 是模块的输入参数**，值由调用方提供（命令行 `-var`、`TF_VAR_` 环境变量、`.tfvars` 文件，或者 default）。用在「使用者需要能改」的东西上，比如环境名、区域、实例大小。
- **local 是模块内部的计算结果或常量**，外部不能覆盖。用来消除重复（比如统一的命名前缀、公共 tags）和给复杂表达式起名字，提高可读性。
- **output 是模块的返回值**。在根模块里，apply 后打印出来，也能用 `terraform output` 被 CI 脚本读取；在子模块里，是父模块拿到子模块资源信息（比如子网 ID）的唯一途径。

加分点：能说出「不要把 local 当 variable 用」——如果一个值需要因环境不同而改变，应该是 variable（或者像今天这样用 variable 去查 local 里的表），而不是让人去改 local 的代码。

### 面试题 2：output 标了 `sensitive = true`，密码就安全了吗？

参考回答：**不安全，它只是不在 CLI 输出里显示。**

- 值在 **state 文件里是明文**，任何能读 state 的人都能看到密码。
- `terraform output -raw` 和 `-json` 依然会打出明文。

真正的保护要靠：

1. state 存在**加密、有访问控制的 remote backend**（比如 Azure Storage Account 开启加密并用 RBAC 限制访问、S3 开 SSE 并限 IAM），绝不提交到 git。
2. 密码本身尽量不经过 Terraform：由 Key Vault / Secrets Manager 管理，应用运行时自己去取；Terraform 只管理「谁能读这个 secret」的权限。
3. 必须传进 Terraform 时，用 `TF_VAR_` 环境变量或 CI 的 secret 注入，不写进代码和 tfvars。
