# Day 22/90 · Terraform 第 4/15 课 · outputs 与 locals

预计用时：30–45 分钟

> 本文约定：凡是写成 `<尖括号>` 的都是**占位符**，你要换成自己的值；没有尖括号的文字都是**原样照抄**的。

---

## 1. 为什么要学

你在工作里改 Azure Policy 是走 GitLab MR + CI apply 的。CI 跑完 `terraform apply` 之后，下一个步骤经常要拿到「刚建出来的东西」的信息，比如 policy assignment 的 ID、某个资源的名字，去做冒烟测试或写进报告。这些值**就是靠 output 交出来的**：CI 里一行 `terraform output -raw <名字>` 就能取到。

另一边，50 多个订阅、几十个 app team，命名规则和公共 tag 在代码里到处重复。**locals 就是用来消灭这种重复的**：命名前缀、公共 tag 只拼一次，所有资源都引用它，改规则只改一处。

面试里「variable、local、output 有什么区别」几乎是 Terraform 必问题，今天讲透。

---

## 2. 回顾：到现在为止你会的

- 第 1 课：`init / plan / apply / destroy`，`local_file` 资源
- 第 2 课：HCL 语法、`resource "<类型>" "<名字>" { ... }`、用 `<类型>.<名字>.<属性>` 引用资源
- 第 3 课：`variable` 块、类型、`validation`、`var.<变量名>` 引用、`-var` 传值

今天加两个块：`output`（往外交值）和 `locals`（内部算值）。

---

## 3. 知识点详解

### 3.1 output 块：把值「交出去」

最小例子（可以直接复制到一个空文件夹的 `main.tf` 里跑）：

```hcl
resource "terraform_data" "demo" {
  input = "hello"
}

output "demo_id" {
  description = "demo 资源的 ID"
  value       = terraform_data.demo.id
}
```

逐行解释：

- `resource "terraform_data" "demo"`：`terraform_data` 是 Terraform **自带**的资源，不用下载 provider。它什么也不创建，只是把 `input` 的值存进 state，并自动生成一个随机 `id`。今天练习 1、2 用它，就是为了专心练 output，不被 provider 干扰。
- `output "demo_id" {`：声明一个输出，名字叫 `demo_id`。名字是你自己起的，只能用字母、数字、下划线、短横线。
- `description = "..."`：说明这个输出是什么。**不是必须的，但生产代码一律要写**——别人看 module 的时候全靠它。
- `value = terraform_data.demo.id`：**唯一必须写的参数**，就是要交出去的值。

运行 `terraform apply` 后，结尾会打印：

```
Outputs:

demo_id = "a1b2c3d4-...."
```

### 3.2 三种读取 output 的方式（重点：脚本里用 -raw）

apply 之后，output 的值存在 state 里，随时可以读：

```bash
terraform output              # 列出所有 output
terraform output demo_id      # 只看一个，字符串带双引号："a1b2c3d4-..."
terraform output -raw demo_id # 只看一个，不带引号：a1b2c3d4-...
terraform output -json        # 所有 output 以 JSON 输出，给程序解析用
```

为什么要区分？看这个脚本：

```bash
id="$(terraform output -raw demo_id)"
echo "新资源 ID 是 $id"
```

- 用 `-raw`：`$id` 是 `a1b2c3d4-...`，干净。
- 不用 `-raw`：`$id` 是 `"a1b2c3d4-..."`，**带着双引号**，拿去拼 URL、传给别的命令就出错。

结论：**人看用 `terraform output`，脚本和 CI 里取单个字符串一律用 `-raw`**。

### 3.3 value 里能放什么？什么时候值才「知道」？

value 可以是任何表达式，下面这些写法都可以：

- `value = "固定字符串"`：字面量
- `value = var.env`：变量
- `value = local.name_prefix`：局部值（3.4 讲）
- `value = terraform_data.demo.id`：资源属性
- `value = "${var.env}-web"`：字符串插值

注意：像 `id` 这种**资源建出来才有**的属性，`terraform plan` 的时候还不知道，plan 里会显示：

```
Changes to Outputs:
  + demo_id = (known after apply)
```

这不是错，意思是「apply 之后才知道」。

还有一个坑：**新加的 output，不 apply 就读不到**。你在代码里刚加了 `output "x"`，直接跑 `terraform output x` 会说找不到——因为 output 的值是存在 state 里的，代码改了但 state 还没更新。跑一次 `terraform apply` 就有了。

### 3.4 locals：内部算一次，到处复用

```hcl
variable "app_name" {
  type    = string
  default = "billing"
}

variable "env" {
  type    = string
  default = "dev"
}

locals {
  name_prefix = "${var.app_name}-${var.env}"
  owner       = "platform-team"
}

output "prefix" {
  value = local.name_prefix
}
```

逐行解释：

- `locals {`：定义局部值的块。**块名是复数 `locals`**。
- `name_prefix = "${var.app_name}-${var.env}"`：定义一个叫 `name_prefix` 的局部值。`"${...}"` 是字符串插值（第 2 课学过），`${}` 里面的表达式会被替换成值。默认情况下结果是 `billing-dev`。
- `owner = "platform-team"`：一个 locals 块里可以定义多个值，一行一个。
- `value = local.name_prefix`：**引用时是单数 `local.`**。这是初学者最高频的错误，记住口诀：**定义用复数 locals，引用用单数 local**。

locals 里的值可以引用：变量（`var.x`）、别的局部值（`local.y`）、资源属性。比如：

```hcl
locals {
  name_prefix = "${var.app_name}-${var.env}"
  web_name    = "${local.name_prefix}-web" # 引用了上一个 local
}
```

结果：`web_name` = `billing-dev-web`。

**为什么不直接到处写 `"${var.app_name}-${var.env}"`？** 因为哪天命名规则改成 `env-app` 的顺序，你要满文件找着改，漏一个就命名不一致。用 local，只改一处。

### 3.5 map 按 key 取值（练习 3 要用）

第 3 课学过 map 类型（一张「key → value」的表）。取值的写法是 `表[key]`：

```hcl
locals {
  sizes = {
    dev  = "small"
    prod = "large"
  }
  size = local.sizes[var.env]
}
```

- `local.sizes` 是整张表。
- `local.sizes[var.env]`：用 `var.env` 的值当 key 去查表。`var.env` 是 `dev` 时得到 `small`，是 `prod` 时得到 `large`。
- 如果 key 不存在（比如 `var.env` 是 `test`），plan 会直接报错。这就是为什么练习 3 的 `env` 变量加了 validation，只允许 `dev` 和 `prod`。

这是「按环境选不同配置」最常见、最简单的写法，比写一堆条件判断清楚得多（条件表达式第 9 课才讲）。

### 3.6 sensitive：把敏感值遮住

变量可以标 `sensitive = true`（第 3 课学过）。**如果一个 output 的值用到了敏感变量（哪怕只是拼在字符串里），这个 output 也必须标 `sensitive = true`**，否则 Terraform 在 validate / plan 时直接报错：

```
Error: Output refers to sensitive values
```

正确写法：

```hcl
variable "db_password" {
  type      = string
  sensitive = true
}

output "db_connection" {
  description = "数据库连接串（含密码）"
  value       = "postgres://app:${var.db_password}@db.internal:5432/shop"
  sensitive   = true
}
```

标了以后：

- `terraform apply` 和 `terraform output` 显示的是 `db_connection = <sensitive>`，被遮住，不会出现在 CI 日志里。
- 但 `terraform output -raw db_connection` 和 `-json` **会打出明文**——这是故意设计的，给需要真实值的脚本用。
- **state 文件里存的永远是明文**。`sensitive` 只管「屏幕上显不显示」，**不加密**。所以 state 本身必须放在有权限控制的地方（第 13 课讲 remote backend）。

敏感变量怎么传值？**不要写进代码当 default，也不要写进会提交到 git 的文件**。最基本的做法是环境变量：

```bash
export TF_VAR_db_password='practice-only'
terraform apply
```

Terraform 会自动把名叫 `TF_VAR_<变量名>` 的环境变量当成对应变量的值。上面这行就等于给 `var.db_password` 赋值 `practice-only`。真实项目里，CI 会从 secret 存储（GitHub Secrets、Azure Key Vault 等）把值塞进这个环境变量。

### 3.7 variable / local / output 一句话区分

- **variable 是入口**：值从外面来（`-var`、`TF_VAR_`、tfvars 文件、default），使用者可以改。
- **local 是内部计算**：值在代码里算出来，使用者**改不了**。用来避免重复、给复杂表达式起名字。
- **output 是出口**：把值交给外面——给人看、给 CI 脚本用、以后给调用这个 module 的上层用（第 11 课讲 module）。

判断法则：「这个值需要让使用者能改吗？」要 → variable；不要、只是内部拼出来 → local。「这个值外面需要拿到吗？」要 → output。

### 3.8 练习 3 会用到的两个小知识

**`path.module`**：当前 `.tf` 文件所在的目录。`"${path.module}/app.env"` 的意思是「在 main.tf 旁边的 app.env」。在根目录直接跑时它的值是 `.`，所以结果是 `./app.env`。用它而不是写死路径，是为了以后这段代码被放进 module 时，文件依然写到 module 自己的目录里。

**`local_file` 的 `file_permission`**：不写的话默认是 `0777`（所有人可读可写可执行）。配置文件只需要 `0644`（自己可读写，别人只读）。**生产代码要显式写最小权限**，这和 Linux 第 5 课讲的权限是同一个道理。

---

## 4. 练习（3 道）

每道题一个文件夹，题目要求写在 `main.tf` 最上面的注释里。

| 文件夹 | 类型 | 内容 |
|---|---|---|
| `ex1-outputs/` | 填空 | 用 locals 拼 `billing-dev`，写两个 output（3 个 TODO，每个 1–2 行） |
| `ex2-fix/` | 改错 | 4 处错误：locals 块名、local 引用前缀、资源名、敏感 output |
| `ex3-config-file/` | 小实战 | 用 locals 生成 `orders-dev.env` 配置文件，并交出 3 个 output（约 12 行） |

**每道题写完的固定流程**（在 `day22-terraform-outputs-locals` 文件夹里执行，`<题目文件夹>` 换成 `ex1-outputs` 等）：

```bash
terraform -chdir=<题目文件夹> fmt        # 自动对齐等号
terraform -chdir=<题目文件夹> init
terraform -chdir=<题目文件夹> apply      # 输入 yes
terraform -chdir=<题目文件夹> output
```

`-chdir=<目录>` 的意思是「进到这个目录里执行」，省得来回 cd。

练习 2 手动跑之前，先执行一次（原样照抄）：

```bash
export TF_VAR_db_password='practice-only'
```

**关于 fmt**：Terraform 要求同一组连续的 `=` 上下对齐，比如：

```hcl
  description = "xxx"
  value       = local.name_prefix
```

`value` 后面补了空格，跟 `description` 的 `=` 对齐。你手写时不用管，写完跑一下 `terraform fmt` 会自动对齐。check.sh 会用 `fmt -check` 检查，不对齐就判失败。

---

## 5. 自动检查

三道题都做完后，在 `day22-terraform-outputs-locals` 文件夹里：

```bash
chmod +x check.sh   # 第一次需要，给脚本执行权限
./check.sh
```

check.sh 会对每道题：init → validate → fmt -check → 真实 apply → 读 output 比对 → 用 `-var env=prod` 再 apply 一次确认没写死 → destroy 清理。失败时会告诉你哪一题、哪条要求、往哪改，并贴出 Terraform 的原始报错。

练习 3 的 init 要下载 `hashicorp/local` provider，需要联网。

---

## 6. 常见坑

1. **`locals` 和 `local.` 搞反**。定义块用复数 `locals { }`，引用用单数 `local.名字`。写成 `local { }` 会报 `Blocks of type "local" are not expected here. Did you mean "locals"?`；写成 `locals.名字` 会报 `Reference to undeclared resource`（Terraform 把 `locals` 当成了一个资源类型）。
2. **脚本里用 `terraform output 名字` 而不是 `-raw`**，结果拿到的字符串带着双引号，拼出来的 URL / 文件名全错。
3. **以为 `sensitive = true` 就安全了**。它只遮屏幕显示，state 里照样是明文，`output -raw` 也照样打明文。
4. **加了新 output 没 apply 就去读**，提示找不到。output 存在 state 里，必须 apply 一次。
5. **写死值不用变量**。比如直接写 `"billing-dev"`，默认情况下看起来对，一换环境就错。check.sh 会用 `-var env=prod` 再跑一次专门抓这个。

---

## 7. 做完之后

```bash
git add day22-terraform-outputs-locals
git commit -m "day22 terraform outputs and locals"
git push
```

`.gitignore` 已经把 `.terraform/`、`terraform.tfstate*` 和生成的 `.env` 文件排除了——state 文件可能含敏感值（见 3.6），**永远不要提交 state**。`.terraform.lock.hcl`（练习 3 init 后出现）要提交，原因第 6 课讲。
