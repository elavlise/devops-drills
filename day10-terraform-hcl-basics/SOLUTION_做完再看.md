# Day 10 参考答案 · Terraform 第 2 课 · HCL 语法与 resource

> 三道题都通过、或者卡住 20 分钟以上再看。看完把答案合上，自己重写一遍。
> 下面代码只列出 resource 部分，`terraform { ... }` 块保持原样。
> 等号对齐以你本机 `terraform fmt` 跑出来的结果为准。

---

## 练习 1：填空

```hcl
resource "local_file" "hello" {
  filename        = "${path.module}/hello.txt"
  content         = "Hello, HCL!\n"
  file_permission = "0644"
}

resource "local_file" "copy" {
  filename = "${path.module}/copy.txt"

  content = local_file.hello.content

  file_permission = "0644"
}
```

为什么这样写：

- `resource "local_file" "hello" {`：块类型 + 资源类型 + 本地名字 + 左花括号，一个都不能少。文件末尾那个 `}` 就是和它配对的。
- `"${path.module}/hello.txt"`：路径从模块目录算起。检查器用 `-chdir` 在另一个目录运行 terraform，如果你写成 `"hello.txt"` 也能跑（相对路径按运行目录算），但在真实项目里，模块被别的目录调用时文件会落到意想不到的地方。**所有路径都用 `path.module` 开头是好习惯。**
- `"Hello, HCL!\n"`：`\n` 让文件以换行结尾。Linux 上文本文件以换行结尾是惯例，很多工具（`wc -l`、`cat` 拼接）都依赖它。
- `file_permission = "0644"`：必须是字符串。不写的话默认 `"0777"` 扣 umask，生成 755 —— 检查器会判失败。
- `content = local_file.hello.content`：**直接引用，不加引号也不加 `${}`**。

捷径写法点名：

- `content = "${local_file.hello.content}"`：能跑，结果一样，检查器也能过（不同版本的 `terraform fmt` 可能会把它自动改写成直接引用，跑一次 fmt 就行）。但这是 Terraform 0.11 时代的老写法，**单独一个引用时不要包 `"${}"`**，只有拼接字符串时才用插值。
- `content = "Hello, HCL!\n"`（在 copy 里把文字再抄一遍）：结果一样，但**检查器会判失败**（找不到 `local_file.hello.content`）。代价：以后改 hello 的内容，copy 不会跟着变，两处配置悄悄不一致——这正是引用要解决的问题。

---

## 练习 2：改错

```hcl
resource "random_pet" "server" {
  length    = 2
  separator = "-"
}

resource "local_file" "inventory" {
  filename = "${path.module}/inventory.txt"

  content = "server=${random_pet.server.id}\n"

  file_permission = "0644"
}
```

四处错误：

1. `length: 2` → `length = 2`。HCL 用等号赋值，冒号是 YAML/JSON 的习惯。
2. `"local_files"` → `"local_file"`。资源类型名是 provider 定死的，多一个 s 就是「provider 不支持这个资源类型」。真实工作中这种错最常见于 `azurerm_` 资源名拼写，**查 Registry 文档复制类型名**，别凭记忆敲。
3. `'...'` → `"..."`。HCL 字符串只认双引号。
4. `"server=random_pet.server.id\n"` → `"server=${random_pet.server.id}\n"`。没有 `${}` 就是普通文字。这是四个错里最危险的一个：**validate 和 apply 都不报错**，只有看结果才发现不对。所以 plan 的输出要真的去读，而不是只看有没有报错。

捷径写法点名：

- 把 random_pet 删掉，`content = "server=brave-otter\n"` 写死：**检查器会判失败**（要求 main.tf 里有 `${random_pet.server.id}`）。这不是改错，是绕开题目。

---

## 练习 3：骨架补全

```hcl
resource "random_integer" "port" {
  min = 8000
  max = 8999
}

resource "random_pet" "app" {
  length = 2
  prefix = "app"
}

resource "local_file" "app_conf" {
  filename        = "${path.module}/app.conf"
  file_permission = "0640"
  content         = <<-EOT
    app_name=${random_pet.app.id}
    port=${random_integer.port.result}
    env=dev
  EOT
}

resource "local_file" "runbook" {
  filename        = "${path.module}/RUNBOOK.txt"
  file_permission = "0644"
  content         = "check: curl http://localhost:${random_integer.port.result}/health\n"
}
```

为什么这样写：

- `random_integer` 的 `min` / `max` 两端都包含，8000–8999 正好是题目要求。生成的数字在**属性 `result`** 里——这是从 Registry 文档的 Attributes Reference 查到的，不是猜的。
- `prefix = "app"`：random_pet 生成的 id 变成 `app-<形容词>-<名词>`。`length = 2` 是默认值，写出来是为了让读代码的人一眼看懂，生产代码里「重要的默认值显式写出来」是加分项。
- `<<-EOT`（带减号）：把内容整体缩进，生成的文件里每行仍然顶格。heredoc 结尾自带换行，所以 3 行内容正好 3 行文件。
- **两个文件引用同一个 `random_integer.port`**：端口只在一个地方产生，两处永远一致。这就是「单一事实来源」，以后改范围只改一处。
- 依赖顺序你没写，Terraform 自己从引用推出来：先建 random_integer 和 random_pet（两者互不依赖，会并行建），再建两个 local_file。
- 0640 vs 0644：配置文件以后很可能放连接串、密码，默认就不给其他用户读；运维手册公开给大家看，0644。

捷径写法点名：

- 用 `random_integer.port.id`：能跑，**检查器也接受**，因为 id 是同一个数字的字符串形式。但语义上 `result` 才是「生成的数字」，以后要拿它做数学运算（比如 `result + 1`）时 `result` 是 number 类型，更合适。
- 用 `"app_name=${...}\nport=${...}\nenv=dev\n"` 一行拼：结果一样，但**检查器会判失败**（要求 heredoc）。代价：行一多就没法读、没法 review。
- 用 `<<EOT`（不带减号）且内容缩进：缩进会原样进文件，`app_name=` 前面多了空格，**检查器判失败**。不带减号时只能让内容顶格写，破坏代码缩进，所以几乎总用 `<<-EOT`。
- 端口在 RUNBOOK 里写死 `8080`：**检查器判失败**（端口不一致 + 找不到第二处引用）。代价：两个文件迟早对不上，半夜排障时照着 RUNBOOK 去 curl，连的是错的端口。

---

## 面试题

### Q1：Terraform 是怎么决定先建哪个资源、后建哪个资源的？

**答**：Terraform 不按代码在文件里的先后顺序执行，而是根据资源之间的**引用**构建一张依赖图（有向无环图，DAG）。一个资源的参数里引用了另一个资源的属性（比如 `random_pet.server.id`），就形成一条**隐式依赖**，被引用的先建。互相没有依赖的资源会**并行**创建（默认并发数 10，可以用 `-parallelism` 调）。销毁时顺序反过来。如果两个资源之间有依赖但代码里没有引用能体现（比如某个应用依赖一条防火墙规则先生效），就要用 `depends_on` 写**显式依赖**——但能用引用表达的就不要用 depends_on。

加分点：能说出 `terraform graph` 命令可以把这张依赖图导出来看。

### Q2：`terraform fmt`、`terraform validate`、`terraform plan` 分别检查什么？哪个会连云？CI 里怎么排？

**答**：

- `terraform fmt -check`：只检查**格式**（缩进、等号对齐），不关心对错，不需要 init，不连任何东西。最快，放 CI 第一步。
- `terraform validate`：检查**语法和配置本身是否自洽**——参数名对不对、类型对不对、引用的资源存不存在、必填参数有没有写。需要先 `init`（要拿到 provider 的 schema），但**不连云 API、不读 state**。所以它查不出「这个名字在云上已经被占用了」或「字符串内容写错了」这类问题。
- `terraform plan`：读 state、**调用云 API 刷新真实资源的现状**，然后算出要做的增删改。它需要凭据，会连云。

CI 里的顺序：`fmt -check` → `init` → `validate` → `plan`，从便宜到贵，越早失败越省时间。apply 一般只在合并到主分支、并且有人审过 plan 之后才跑。
