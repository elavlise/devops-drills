# Day 16/90 · Terraform 第 3/15 课 · variables、类型、validation

预计用时：30–45 分钟

---

## 一、为什么要学

同一套 Terraform 代码，要部署 dev、staging、prod 三个环境，区别只是名字、副本数、机器规格。不用变量，你就得复制三份代码，改一处漏两处。

真实工作里，variable 就是一个 module 的「输入接口」：app team 往里填值，平台团队用 `type` 和 `validation` 把错误值挡在 `plan` 阶段。比如有人把 `environment` 写成 `"Prod"`、把副本数写成 0，提 merge request 时 CI 跑 `plan` 直接红灯，根本到不了 `apply`。**拦在 plan 阶段的错，成本是零；漏到 apply 阶段的错，成本是一次事故。**

面试里「Terraform 变量有几种赋值方式、优先级是什么」几乎必问。

---

## 二、知识点详解

### 1. 声明一个变量：`variable` 块

```hcl
variable "app_name" {
  description = "应用名"
  type        = string
  default     = "web"
}
```

逐行解释：

- `variable "app_name"`：声明一个名叫 `app_name` 的输入变量。名字用小写加下划线。
- `description`：给人看的说明。不影响运行，但生产代码必须写，别人用你的 module 时靠它知道这个变量干嘛的。
- `type = string`：类型约束。**`string` 是关键字，不加引号**。写成 `type = "string"` 会报错。
- `default = "web"`：默认值。有默认值的变量是「可选的」，不传就用默认值；**没有 default 的变量是「必填的」**。

### 2. 引用变量：`var.名字`

```hcl
resource "local_file" "hello" {
  filename = "${path.module}/out/hello.txt"
  content  = "app=${var.app_name}\n"
}
```

- 引用变量一律写 `var.app_name`，**`var.` 前缀不能省**，在任何地方都一样，包括变量自己的 validation 里。
- `"app=${var.app_name}\n"`：在字符串里嵌入变量，用 `${ }` 包起来，这叫**插值**。`\n` 是换行。
- 不在字符串里时，直接写 `var.app_name`，不用 `${}`。例如 `filename = var.path`。
- `path.module`：当前 .tf 文件所在目录，Terraform 内置的值（第 1 课用过）。

### 3. 基本类型：string、number、bool

```hcl
variable "replicas" {
  type    = number
  default = 2
}

variable "debug" {
  type    = bool
  default = false
}
```

- `number`：数字，整数小数都行。默认值写 `2`，不加引号。
- `bool`：只有 `true` 和 `false`，不加引号。
- 插进字符串里时，数字和布尔会自动变成文字：`"replicas=${var.replicas}"` 得到 `replicas=2`，`"debug=${var.debug}"` 得到 `debug=false`。

**类型的意义在于拦截错误值。** 如果 `replicas` 的类型是 `number`，有人传 `-var 'replicas=abc'`，Terraform 立刻报错：

```text
Error: Invalid value for input variable
... a number is required.
```

注意 Terraform 会做**宽松转换**：传 `"2"`（字符串）给 number 类型，会自动转成 2，不报错；但 `"abc"` 转不成数字，就报错。

如果不写 `type`，变量就是「什么都收」，`abc` 也照单全收，错误要到很后面才暴露。**生产代码每个变量都要写 type。**

### 4. 集合类型：list、map

```hcl
variable "ports" {
  type    = list(number)
  default = [80, 443]
}

variable "tags" {
  type = map(string)
  default = {
    owner = "platform-team"
    env   = "dev"
  }
}
```

- `list(number)`：**有顺序**的一串值，每个都必须是 number。用方括号 `[ ]`，逗号分隔。
- 取 list 的元素用下标，**从 0 开始**：`var.ports[0]` 是 `80`，`var.ports[1]` 是 `443`。
- `map(string)`：一组「键 = 值」，值都必须是 string。用花括号 `{ }`，一行一对，不用逗号。
- 取 map 的值：`var.tags["owner"]` 得到 `"platform-team"`。

### 5. 结构类型：object

当一个变量里要装**不同类型**的字段，用 object：

```hcl
variable "db" {
  type = object({
    host = string
    port = number
  })
  default = {
    host = "db.internal"
    port = 5432
  }
}
```

- `object({ ... })`：规定这个变量必须有哪些字段、每个字段什么类型。这里 `host` 是字符串，`port` 是数字。
- 取字段用点：`var.db.host` 得到 `"db.internal"`，`var.db.port` 得到 `5432`。
- 和 map 的区别：**map 的所有值同一种类型、键随意；object 的键固定、每个键类型可以不同。** 真实 module 里 object 用得非常多（例如传一整组网络配置）。

### 6. 常用的 4 个函数（今天练习会用到）

```hcl
length(["a", "b", "c"])           # 3：列表有几个元素
length("shop")                    # 4：字符串有几个字符
contains(["dev", "prod"], "dev")  # true：列表里有没有这个值（区分大小写）
lower("Shop-API")                 # "shop-api"：转小写
join(",", ["a", "b"])             # "a,b"：用逗号把列表拼成一个字符串
```

函数在 Terraform 第 9 课系统讲，今天只用这几个。

### 7. 给变量赋值的 5 种方式

假设 `replicas` 没有默认值（必填）：

```bash
# ① 命令行 -var
terraform plan -var 'replicas=3'

# ② 环境变量 TF_VAR_<变量名>
export TF_VAR_replicas=3
terraform plan

# ③ terraform.tfvars：放在目录里，Terraform 自动读取
# ④ xxx.auto.tfvars：同样自动读取

# ⑤ -var-file 指定任意文件
terraform plan -var-file=prod.tfvars
```

`.tfvars` 文件的写法就是「变量名 = 值」，不写 `var.`、不写 `variable` 块：

```hcl
environment = "prod"
replicas    = 3
app_name    = "shop-api"
```

**优先级（后面的覆盖前面的）：**

```text
default < 环境变量 TF_VAR_xxx < terraform.tfvars < *.auto.tfvars < 命令行 -var / -var-file
```

命令行上的 `-var` 和 `-var-file` 之间，按**出现顺序**，后写的赢。所以 `-var-file=dev.tfvars -var 'replicas=10'` 最终 replicas 是 10。今天的检查器就是这样「在 dev.tfvars 的基础上改一个值」来测你的 validation 的。

**必填变量没给值会怎样：** 交互式运行时 Terraform 会停下来问你；加了 `-input=false`（CI 里必须加）就直接报错 `No value for required variable`。

**zsh 用户注意：** 传 list、map 这种复杂值，整段必须用单引号包住：

```bash
terraform plan -var 'ports=[8080, 8443]'
```

不加引号，zsh 会把 `[ ]` 当成文件名通配符，报 `zsh: no matches found`。

**真实工作中的组织方式：** 每个环境一个 tfvars（`dev.tfvars`、`prod.tfvars`），CI 里 `terraform plan -var-file=prod.tfvars`。同一份代码，不同的值。

### 8. validation：自定义校验规则

`type` 只能管「是不是数字」，管不了「数字是不是在 1 到 10 之间」。这就要 validation：

```hcl
variable "replicas" {
  description = "副本数"
  type        = number

  validation {
    condition     = var.replicas >= 1 && var.replicas <= 10
    error_message = "Replicas must be between 1 and 10."
  }
}
```

逐行解释：

- `validation { }`：写在 variable 块**里面**。一个变量可以有多个 validation 块，每个都必须通过。
- `condition`：一个结果为 true / false 的表达式。**true 放行，false 报错**。
- `var.replicas >= 1 && var.replicas <= 10`：`>=` 大于等于，`<=` 小于等于，`&&` 是「并且」，两边都 true 才是 true。还有 `||`（或者）、`!`（取反）、`==`（等于）、`!=`（不等于）。
- `error_message`：校验失败时显示给用户的话。

再看两个最常用的写法：

```hcl
# 只能是几个固定值之一
validation {
  condition     = contains(["dev", "staging", "prod"], var.environment)
  error_message = "Environment must be one of: dev, staging, prod."
}

# 字符串长度范围
validation {
  condition     = length(var.app_name) >= 3 && length(var.app_name) <= 20
  error_message = "App name must be 3 to 20 characters long."
}
```

「必须全小写」怎么判断？一个字符串全小写，等价于它转小写之后和原来一样：`var.app_name == lower(var.app_name)`。`"shop-api"` 转小写还是 `"shop-api"`，相等，true；`"Shop-api"` 转小写变成 `"shop-api"`，不相等，false。

关于 `error_message` 的写法：老版本 Terraform **强制要求**它是完整的英文句子，大写字母开头、句号或问号结尾，否则直接报错。新版本放宽了，但为了在任何版本上都不出问题，**统一用英文、大写开头、句号结尾**。

校验失败时，`plan` 会这样报错并退出（退出码非 0，CI 就会红）：

```text
Error: Invalid value for variable

  on main.tf line 18:
  18: variable "replicas" {

Replicas must be between 1 and 10.
```

### 9. sensitive：一句话了解

```hcl
variable "db_password" {
  type      = string
  sensitive = true
}
```

`sensitive = true` 只让 Terraform 在 plan/apply 的**屏幕输出**里把值显示成 `(sensitive value)`。**它不加密 state 文件，state 里仍是明文。** 密码不能写进 tfvars 再提交到 git，实际工作里用 `TF_VAR_db_password` 环境变量（CI 里从 secret 注入）或者 Key Vault 一类的密钥服务。

### 10. 写完先跑 fmt

`terraform fmt` 会把等号对齐、缩进统一成官方格式。检查器第一步就是 `terraform fmt -check`，格式不对直接判失败。每次改完先跑：

```bash
terraform fmt
```

---

## 三、练习

| 题 | 文件 | 类型 | 内容 |
|---|---|---|---|
| 1 | `exercise1/main.tf` | 填空 | 给 5 个变量补 type 和 default；把 3 个占位符换成变量引用 |
| 2 | `exercise2/main.tf`、`exercise2/terraform.tfvars` | 改错 | 4 处错误，每处都有 BUG 标记和错误类型提示 |
| 3 | `exercise3/main.tf` + 你新建的 `exercise3/prod.tfvars` | 骨架 | 给 3 个变量手写 validation，再写一个 prod.tfvars（约 15 行） |

每题的具体要求写在文件顶部注释里。

### 运行检查

```bash
cd day16-terraform-variables
./check.sh        # 检查全部
./check.sh 3      # 只检查练习 3
```

检查器会对每题做：`terraform fmt -check` → `init` → `validate` → `apply` → 逐字比对生成的文件 → 故意传错误值，确认 `plan` 被拦下 → 传边界值，确认 `plan` 放行。每个练习目录第一次运行要下载 hashicorp/local provider，需要联网，稍等十几秒。

---

## 四、常见坑

1. **`type = "string"` 加了引号。** 类型是关键字，不是字符串。同理 `list(string)`、`map(string)` 都不加引号。
2. **漏了 `var.` 前缀。** 写成 `environment` 而不是 `var.environment`，报 `Invalid reference`。在变量自己的 validation 里也一样要写 `var.`。
3. **list 下标从 1 开始数。** 第一个元素是 `[0]`。
4. **边界值用错比较符。** 题目说「1 到 10，含两端」，要用 `>=` 和 `<=`。写成 `>` 或 `<`，边界值 1 或 10 就被误杀了。检查器专门测边界值。
5. **zsh 里传 list 没加单引号**，报 `zsh: no matches found`。复杂值一律 `-var '...'`。
6. **把密码写进 terraform.tfvars 提交到 git**，以为 `sensitive = true` 就安全了。它只遮屏幕，不加密 state，更管不了 git 历史。

---

## 五、做完后

```bash
git add day16-terraform-variables
git commit -m "day16 terraform variables"
git push
```

本课目录里有一个隐藏的 `.gitignore`（以点开头，macOS 默认看不到，用 `ls -a` 查看），它让 `.terraform/`、`*.tfstate`、`out/` 不进 git。`.terraform.lock.hcl` 要提交，原因第 6 课讲。
