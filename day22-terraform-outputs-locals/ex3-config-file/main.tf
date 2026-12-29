# ==================================================================
# 练习 3（小实战）：用 locals 生成一个应用配置文件，再用 output 交出结果
# ==================================================================
#
# 场景：每个应用每个环境都要一份 .env 配置文件。名字、日志级别都按环境变化。
#       我们用 locals 把「名字怎么拼、内容长什么样」集中写一次，
#       然后用 local_file 资源把文件真正写到磁盘上。
#
# ---------- 期望结果（下面的文字要原样出现，不是占位符） ----------
#
# 默认运行（env = dev）时，本文件夹里会生成文件 orders-dev.env，内容正好 3 行：
#
#   APP_NAME=orders-dev
#   PORT=8080
#   LOG_LEVEL=debug
#
# 运行时传 -var env=prod，会生成文件 orders-prod.env，内容正好 3 行：
#
#   APP_NAME=orders-prod
#   PORT=8080
#   LOG_LEVEL=warn
#
# 每行末尾都有换行符（包括最后一行），等号两边没有空格。
# 上面的 orders / dev / 8080 / debug 都必须来自变量或 locals，不许写死。
#
# ---------- 硬性要求 ----------
#   1. local.name_prefix 至少被引用 2 次：一次用在文件名里，一次用在 APP_NAME= 那一行里。
#      （这就是 locals 的意义：名字只拼一次，到处复用。）
#   2. local_file 必须写 file_permission = "0644"（不写的话默认是 0777，人人可写，不安全）。
#   3. 三个 output 都要有 description。
#
# 写完后：
#   terraform -chdir=ex3-config-file fmt
#   terraform -chdir=ex3-config-file init      ← 这一题要下载 hashicorp/local provider，需要联网
#   terraform -chdir=ex3-config-file apply
#   cat ex3-config-file/orders-dev.env
# 最后 ./check.sh
# ==================================================================

terraform {
  required_version = ">= 1.5.0"

  # 照抄即可，Terraform 第 6 课详讲：声明本配置要用 hashicorp/local 这个 provider，版本 2.5.x 以上、3.0 以下
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

variable "app_name" {
  description = "应用名"
  type        = string
  default     = "orders"
}

variable "env" {
  description = "环境名，只能是 dev 或 prod"
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "prod"], var.env)
    error_message = "env 只能是 dev 或 prod。"
  }
}

variable "port" {
  description = "应用监听端口"
  type        = number
  default     = 8080
}

locals {
  # 照抄即可：每个环境对应的日志级别（一张 map 表，key 是环境名，value 是日志级别）
  log_levels = {
    dev  = "debug"
    prod = "warn"
  }

  # TODO 1：name_prefix —— 值是 应用名-环境名，例如 orders-dev
  name_prefix = "${var.app_name}-${var.env}"
  # TODO 2：log_level —— 从 local.log_levels 这张表里，用 var.env 当 key 取值
  #         （map 按 key 取值的写法见 README 第 3.5 节）

  log_level = local.log_levels[var.env]

  # TODO 3：config_filename —— 值是 "${path.module}/" 后面接 name_prefix，再接 .env
  #         必须引用 local.name_prefix，不许重新拼一遍
  config_filename = "${path.module}/${local.name_prefix}.env"

  # TODO 4：config_content —— 上面「期望结果」里那 3 行文字，写成一个字符串
  #         每行末尾用 \n 表示换行；APP_NAME 那行要引用 local.name_prefix，
  #         PORT 那行引用 var.port，LOG_LEVEL 那行引用 local.log_level
  config_content = "APP_NAME=${local.name_prefix}\nPORT=${var.port}\nLOG_LEVEL=${local.log_level}\n"
}

resource "local_file" "config" {
  # TODO 5：三行 —— filename 用 local.config_filename，
  #         content 用 local.config_content，
  #         file_permission = "0644"
  filename        = local.config_filename
  content         = local.config_content
  file_permission = "0644"
}

output "config_path" {
  # TODO 6：description + value（value 是 local_file.config 的 filename 属性）
  description = "this is config path"
  value       = local_file.config.filename
}

output "config_id" {
  # TODO 7：description + value（value 是 local_file.config 的 id 属性，它是文件内容的 SHA1）
  description = "this is config id"
  value       = local_file.config.id
}

output "log_level" {
  # TODO 8：description + value（value 是 local.log_level）
  description = "this is log level"
  value       = local.log_level
}
