# Day 10/90 · Terraform 第 2/15 课 · HCL 语法与 resource

预计用时：30–45 分钟（读教程 15 分钟，练习 20–30 分钟）

---

## 为什么要学

团队把云资源全放进 Terraform 仓库之后，你的日常就变成：打开别人写的 `.tf` 文件，看懂一个 `resource` 块在建什么、它的参数是什么意思、它引用了哪个别的资源，然后改一两行，提 merge request，CI 跑 `fmt -check` / `validate` / `plan`。少一个引号、用错一个冒号，CI 直接红；引用写成了普通字符串，CI 可能是绿的，但部署出去的值是错的——这比红更危险。

今天这一课就是把这门「配置语言」的语法一次讲透：**块、参数、值的类型、字符串插值、heredoc、资源之间的引用**。Day 4 你已经会跑 `init / plan / apply / destroy`，今天开始真正「读写」HCL。

---

## 知识点详解

> 下面的例子都可以自己试。建一个临时目录，不要放进仓库：
> ```bash
> mkdir -p /tmp/hcl-demo && cd /tmp/hcl-demo
> ```

### 1. HCL 只有三种东西：块、参数、表达式

HCL（HashiCorp Configuration Language）就是 `.tf` 文件用的语言。整门语言的骨架只有三样：

```hcl
resource "local_file" "hello" {        # ← 块（block）：类型 + 标签 + 花括号
  filename = "${path.module}/hello.txt" # ← 参数（argument）：名字 = 值
  content  = "Hello\n"                  #    等号右边那一坨叫表达式（expression）
}
```

逐行解释：

- 第 1 行：`resource` 是**块类型**；后面两个带双引号的是**标签（label）**；`{` 开始块的**正文（body）**。
- 第 2 行：`filename` 是参数名，`=` 是赋值，右边是表达式，算出来是一个字符串。
- 第 3 行：同上。注意两行的 `=` 是对齐的——这是 `terraform fmt` 自动对齐的，不是手敲的。
- 第 4 行：`}` 结束块。**每个 `{` 都必须有对应的 `}`**，少一个就是语法错误。

你已经见过的块类型：`terraform { }`（配置 Terraform 本身）、`resource "..." "..." { }`（声明一个要管理的资源）。后面的课还会学 `variable`、`output`、`locals`、`data`、`module`——**全都是同一个语法**：块类型、零到两个标签、花括号。

### 2. resource 块：两个标签各是什么

```hcl
resource "local_file" "hello" {
  ...
}
```

- 第一个标签 `local_file` 是**资源类型**。格式是 `<provider名>_<类型>`：`local_file` 属于 `local` provider，`random_pet` 属于 `random` provider，工作里的 `azurerm_resource_group` 属于 `azurerm` provider。**类型名是 provider 定死的，拼错一个字母就报错。**
- 第二个标签 `hello` 是**本地名字**，你自己起，只在这份代码里用来指代这个资源。规则：字母、数字、下划线、连字符，习惯用小写加下划线（`app_conf`，不用 `AppConf`）。同一类型下不能重名。
- 两个合起来 `local_file.hello` 叫**资源地址**，plan 输出、报错信息、引用里全是用它来指某个资源。

**本地名字不是云上的名字。** `resource "azurerm_resource_group" "main"` 里的 `main` 只在代码里有意义；云上真正的名字是块里 `name = "rg-prod-sea"` 这个参数。面试常问，别混。

### 3. 参数：`名字 = 值`

```hcl
resource "random_integer" "port" {
  min = 8000
  max = 8999
}
```

- 用 `=`，**不是 `:`**。YAML 和 JSON 用冒号，HCL 用等号，写混是最常见的语法错误。
- 一行一个参数，**行尾不加逗号、不加分号**。
- 每个资源类型有哪些参数、哪些必填，看 provider 文档。在 https://registry.terraform.io 搜 provider 名，进 Documentation，找到资源类型，看 **Argument Reference**（你能写的参数，标 Required 的必填）和 **Attributes Reference**（apply 后能读出来的属性）。**会查这个文档是工作中最实用的技能之一。**

### 4. 值的类型

```hcl
name    = "web"            # string  字符串：只能用双引号
port    = 8080             # number  数字：不加引号
enabled = true             # bool    布尔：true / false，不加引号
zones   = ["1", "2", "3"]  # list    列表：方括号，元素之间用逗号
tags    = {                # map     映射：花括号，一行一个 键 = 值
  env  = "dev"
  team = "platform"
}
```

- **字符串只能用双引号 `"..."`。单引号 `'...'` 在 HCL 里是语法错误**（Bash 里单引号是合法的，别带过来）。
- `0644` 这种权限值，`local_file` 要的是**字符串** `"0644"`，所以要加双引号。参数是什么类型，看文档。
- 列表和 map 今天只需要能认出来，第 3、8、9 课会大量用。

想直观感受类型，用 `terraform console`（交互式计算器，空目录也能开）：

```bash
cd /tmp/hcl-demo
terraform console
```

在 `>` 提示符后面依次输入，回车看结果：

```
1 + 2
"port-${8000 + 1}"
["a", "b"]
{ env = "dev" }
```

输入 `exit` 或按 Ctrl+D 退出。

### 5. 字符串：插值、转义、heredoc

**插值 `${ }`**：在双引号字符串里，`${ }` 里面的东西会被**计算**，结果拼进字符串。

```hcl
filename = "${path.module}/hello.txt"
content  = "server=${random_pet.server.id}\n"
```

- `path.module` 是一个内置值，表示「当前这份 `.tf` 文件所在的目录」。文件路径用它开头，不管你在哪个目录运行 terraform，文件都落在模块目录里。
- **关键坑**：`"server=random_pet.server.id"` 没有 `${ }`，Terraform 就把它当普通文字，原样写进文件。不会报错，但结果是错的。

**转义**：双引号字符串里，`\n` 是换行，`\"` 是双引号本身，`\\` 是反斜杠本身。

```hcl
content = "line1\nline2\n"   # 两行，末尾有换行
```

（冷门一句：想输出字面的 `${` 写成 `$${`，今天用不上。）

**heredoc**：多行文本不要用一串 `\n` 去拼，用 heredoc：

```hcl
resource "local_file" "conf" {
  filename = "${path.module}/demo.conf"
  content  = <<-EOT
    name=web
    port=${8000 + 1}
    env=dev
  EOT
}
```

逐行解释：

- `<<-EOT`：开始一段多行字符串。`EOT` 是你自己选的结束标记（惯例写 `EOT`，意思 End Of Text）。
- 中间三行是内容，**里面照样可以用 `${ }` 插值**。
- 最后一行 `EOT`：单独一行，结束。
- `<<-`（带减号）会把每行前面**共同的缩进**去掉，所以你可以把内容缩进得整整齐齐，生成的文件里每行仍然顶格。不带减号的 `<<EOT` 会原样保留缩进——所以几乎总是用 `<<-`。
- heredoc 的结果**最后一行末尾自带换行**，不用再加 `\n`。

上面这个块生成的 `demo.conf` 内容是：

```
name=web
port=8001
env=dev
```

### 6. 引用其他资源：`类型.名字.属性`

```hcl
resource "random_pet" "server" {
  length = 2
}

resource "local_file" "inventory" {
  filename        = "${path.module}/inventory.txt"
  content         = "server=${random_pet.server.id}\n"
  file_permission = "0644"
}
```

- `random_pet.server.id`：读 `random_pet` 类型、名叫 `server` 的资源的 `id` 属性。
- 单独引用、不拼字符串时，**直接写，不加引号也不加 `${ }`**：`content = local_file.hello.content`。要拼进字符串时才用 `"...${...}..."`。
- **引用 = 隐式依赖**。Terraform 看到 inventory 引用了 server，就知道必须先建 server 再建 inventory。你不需要写顺序，Terraform 自己根据引用画出依赖图。
- 在 `terraform plan` 输出里，依赖随机值的内容会显示为 `(known after apply)`，意思是「apply 时才算得出来」。正常现象。

今天要用到的三个资源类型，常用参数和属性（完整版在 Registry 文档里）：

| 资源类型 | 常用参数 | 能引用的属性 |
|---|---|---|
| `local_file` | `filename`（必填）、`content`、`file_permission` | `content`、`filename`、`id` |
| `random_pet` | `length`（单词个数，默认 2）、`prefix`（前缀）、`separator`（分隔符，默认 `-`） | `id`（生成的名字，如 `brave-otter`；加了 `prefix = "app"` 就是 `app-brave-otter`） |
| `random_integer` | `min`、`max`（都必填，两端都包含） | `result`（生成的数字） |

**关于 `file_permission`**：`local_file` 不写这个参数时默认是 `"0777"`（再扣掉系统的 umask，在 Mac 上通常变成 755）。生产里文件权限要明确写，配置文件常用 `"0640"` 或 `"0644"`。这跟 Linux 第 5 课的权限是一回事，到时候会讲数字权限的算法；今天只需要知道：644 = 自己可读写、别人只读；640 = 自己可读写、同组只读、其他人什么都不能做。

### 7. 注释

```hcl
# 推荐：井号注释
// 也行，但团队里统一用 #
/* 多行注释
   很少用 */
```

### 8. fmt 和 validate：提交前必跑

工作流的固定顺序：**写代码 → `terraform fmt` → `terraform init` → `terraform validate` → `terraform plan` → `terraform apply`**。

```bash
terraform fmt        # 把当前目录的 .tf 自动格式化：2 空格缩进、等号对齐。直接改文件
terraform fmt -check # 只检查不改；格式不对就返回非 0。CI 里用这个
terraform validate   # 检查语法、参数名、类型对不对。必须先 init 过
```

- `fmt` 只管格式，不管对错。`validate` 管对错，但不连云、不看 state，所以它查不出「值不合理」或「引用写成了普通字符串」这种问题——那些要看 plan 和结果。
- 报错时 Terraform 会告诉你**文件名和行号**（如 `main.tf line 31`），再给一段说明。**先看行号，再看说明**，别一看见红字就慌。
- 一次可能报好几个错；改掉一个再跑，后面的才会露出来。练习 2 就是这么设计的。

### 9. 检查器会判失败的写法（提前说清）

- 没跑 `terraform fmt`：等号没对齐、缩进不是 2 空格 → `fmt -check` 失败。**写完每道题都先在该目录运行 `terraform fmt`。**
- 用 `:` 赋值、用单引号、少了 `}`、资源类型拼错 → init 或 validate 失败。
- 引用没包在 `${ }` 里 → 语法能过，但生成文件内容不对，检查内容那一步失败。
- 该用引用的地方写死了值（文字抄一遍、端口写死 8080）→ 检查器会在 `.tf` 里找引用，找不到判失败。
- heredoc 里多写了空行，或者 `key = value` 两边加了空格 → 内容比对失败。

### 10. 手动试练习（可选，推荐）

检查器会把代码复制到临时目录去跑，不会弄脏你的仓库。你也可以自己在练习目录里跑，看 plan 长什么样：

```bash
cd ex1_fill
terraform init
terraform plan
terraform apply      # 输入 yes
cat hello.txt
terraform destroy    # 输入 yes，删掉生成的文件
cd ..
```

生成的 `.terraform/`、`*.tfstate`、输出文件都已经写进本课的 `.gitignore`，不会被误提交。

---

## 常见坑

1. **用冒号赋值**：`length: 2` 是 YAML 写法，HCL 必须是 `length = 2`。
2. **单引号**：`'hello'` 在 HCL 里是语法错误，只能用 `"hello"`。
3. **引用写成普通字符串**：`"server=random_pet.server.id"` 能通过 validate，但写进文件的是字面文字。要拼进字符串就必须 `${ }`。
4. **把本地名字当成云上名字**：`resource "x" "main"` 里的 `main` 只是代码里的代号。
5. **忘了 fmt**：本地 apply 成功不代表能过 CI。提交前 `terraform fmt`，CI 里是 `terraform fmt -check`。

---

## 练习

| 题 | 文件 | 类型 | 你要做的 |
|---|---|---|---|
| 1 | `ex1_fill/main.tf` | 填空 | 5 个 TODO，每个写 1 行：resource 块开头、filename、content、file_permission、一个引用 |
| 2 | `ex2_fix/main.tf` | 改错 | 4 处错误，位置和错误类型都标好了 |
| 3 | `ex3_appconf/main.tf` | 骨架补全 | 约 12–15 行：random_integer + random_pet + 两个 local_file，其中一个用 heredoc |

每道题的具体要求写在文件开头的注释里，先读完再动手。**答案在 `SOLUTION_做完再看.md`，三道题都通过或者实在卡住 20 分钟以上再看。**

运行检查（需要联网，init 要下载 provider）：

```bash
cd day10-terraform-hcl-basics
./check.sh       # 检查全部
./check.sh 3     # 只检查第 3 题
```

第一次跑会下载 `local` 和 `random` 两个 provider，慢一点；之后有缓存。

做完：

```bash
git add day10-terraform-hcl-basics
git commit -m "day10 terraform hcl basics"
git push
```
