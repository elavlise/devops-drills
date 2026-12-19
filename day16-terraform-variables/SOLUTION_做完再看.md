# Day 16 参考答案（做完再看）

## 练习 1

变量部分：

```hcl
variable "app_name" {
  description = "应用名"
  type        = string
  default     = "web"
}

variable "replicas" {
  description = "副本数"
  type        = number
  default     = 2
}

variable "debug" {
  description = "是否开启调试模式"
  type        = bool
  default     = false
}

variable "ports" {
  description = "对外端口列表"
  type        = list(number)
  default     = [80, 443]
}

variable "tags" {
  description = "资源标签"
  type        = map(string)
  default = {
    owner = "platform-team"
    env   = "dev"
  }
}
```

（删掉 TODO 注释后，`description`、`type`、`default` 三行连在一起，`terraform fmt` 会把等号对齐成上面的样子。`tags` 的 `default = {` 跨多行，fmt 不把它和上面两行对齐，这是正常的。）

content 那一行：

```hcl
  content = "app=${var.app_name}\nreplicas=${var.replicas}\ndebug=${var.debug}\nfirst_port=${var.ports[0]}\nowner=${var.tags["owner"]}\ndb=${var.db.host}:${var.db.port}\n"
```

为什么这样写：

- 每个变量都写 `type`，Terraform 才能在 plan 阶段拦下 `replicas=abc`、`debug=maybe`、`ports=["a"]` 这种错误值。
- `var.ports[0]`：list 下标从 0 开始。
- `var.tags["owner"]`：map 用方括号加键名取值。写 `var.tags.owner` 也能跑，但方括号写法对任何键名都成立（例如键名里有连字符 `cost-center` 时只能用方括号），团队里统一用方括号更稳。
- `${var.db.host}:${var.db.port}`：两个插值中间夹一个冒号。port 是 number，插进字符串时自动转成文字。

**能跑但不规范的捷径：**

- 不写 `type`，或者全写成 `type = string`。生成的文件内容一模一样，但类型约束失效，错误值一路放行。**检查器会判失败**：它会传 `replicas=abc` 等值，期望 plan 失败，结果 plan 成功了。
- `type = any`：同理，等于没约束。用 `any` 的场景只在通用 module 里极少数确实要收任意结构的地方，初学阶段别碰。

## 练习 2

```hcl
  # BUG 1
  type    = string

    # BUG 2
    condition     = contains(["dev", "staging", "prod"], var.environment)

  # BUG 3
  default = ["10.0.0.0/8", "192.168.0.0/16"]
```

terraform.tfvars：

```hcl
# BUG 4
instance_count = 3
```

解释：

1. 类型是关键字，加引号就成了字符串字面量。很老的 Terraform 0.11 用过 `type = "string"` 这种写法，网上旧文章里还能看到，现在是错误。
2. HCL 里裸写 `environment` 不是任何东西的名字，必须 `var.environment`。
3. `list(string)` 的默认值必须是列表，单个字符串不会被自动包成列表。
4. `"three"` 转不成数字。注意 `"3"`（带引号）其实能被自动转成 3、能跑通检查，但 tfvars 里数字就写数字，别依赖隐式转换，读代码的人一眼就知道类型。

## 练习 3

main.tf 里三个 validation 块：

```hcl
variable "environment" {
  description = "部署环境：dev / staging / prod"
  type        = string

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "Environment must be one of: dev, staging, prod."
  }
}

variable "replicas" {
  description = "副本数：1 到 10"
  type        = number

  validation {
    condition     = var.replicas >= 1 && var.replicas <= 10
    error_message = "Replicas must be between 1 and 10."
  }
}

variable "app_name" {
  description = "应用名：3 到 20 个字符，全部小写"
  type        = string

  validation {
    condition     = length(var.app_name) >= 3 && length(var.app_name) <= 20
    error_message = "App name must be 3 to 20 characters long."
  }

  validation {
    condition     = var.app_name == lower(var.app_name)
    error_message = "App name must be all lowercase."
  }
}
```

app_name 有两条互不相关的规则（长度、大小写），所以拆成**两个** validation 块。也可以合成一个：

```hcl
  validation {
    condition     = length(var.app_name) >= 3 && length(var.app_name) <= 20 && var.app_name == lower(var.app_name)
    error_message = "App name must be 3 to 20 characters long and all lowercase."
  }
```

两种都能通过检查器，取舍是：

- **拆成两个块（推荐）**：哪条规则没过就报哪条的错误信息，用户一眼知道是长度问题还是大小写问题。
- **合成一个块**：少写几行，但错误信息只能笼统地说「长度或大小写不对」，用户还得自己排查是哪个。

prod.tfvars：

```hcl
environment = "prod"
replicas    = 3
app_name    = "shop-api"
```

**能跑但不规范的写法：**

- `var.replicas > 0 && var.replicas < 11`：对整数结果一样，但读的人要在脑子里换算一下「> 0 就是 >= 1」。按需求原文「1 到 10」直接写 `>= 1 && <= 10`，代码即文档。检查器判通过。
- `can(regex("^[a-z0-9-]{3,20}$", var.app_name))`：用正则一次搞定长度和小写，而且更严格（只允许小写字母、数字、连字符）。这是真实项目里很常见的写法，能通过本题检查器。但正则和 `can()` 是 Terraform 第 9 课的内容，今天没要求。
- 在 prod.tfvars 里写 `replicas = "3"`：能被自动转换、能通过检查，但别依赖隐式转换。

## 面试题

### 1. Terraform 给变量赋值有哪些方式？优先级是怎样的？

答：五种来源，优先级从低到高：变量的 `default` → 环境变量 `TF_VAR_<name>` → `terraform.tfvars`（以及 `terraform.tfvars.json`）→ `*.auto.tfvars`（按文件名字母顺序加载）→ 命令行的 `-var` 和 `-var-file`（两者按在命令行上出现的顺序，后者覆盖前者）。没有 default 又没有任何来源提供值的变量是必填的，交互模式下会提示输入，加了 `-input=false` 会直接报错。

实际工作中：通用的默认值写在 `default`，每个环境的差异放在 `dev.tfvars` / `prod.tfvars` 里，CI 通过 `-var-file` 选择环境；密钥类的值通过 `TF_VAR_xxx` 环境变量从 CI secret 注入，不落进任何文件。

### 2. 变量设了 `sensitive = true`，密码就安全了吗？

答：不安全。`sensitive = true` 只是让 Terraform 在 plan/apply 的命令行输出里把值隐藏成 `(sensitive value)`，防止它出现在 CI 日志里。但值仍然以**明文**写进 state 文件。所以还要做到：

- state 放在有访问控制、开了加密的 remote backend 里（例如 Azure Storage Account、S3），不要放本地、更不能提交到 git（第 13 课讲 remote backend）；
- 密码不写进 tfvars 提交到仓库，而是用环境变量从 secret 注入，或者直接让 Terraform 从 Key Vault 之类的密钥服务读取；
- 尽量让应用自己去密钥服务取密码，Terraform 只传 Key Vault 的引用，密码根本不进 state。
