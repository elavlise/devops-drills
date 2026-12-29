# ==================================================================
# 练习 2（改错）：这份代码有 4 处错误，terraform validate 过不了
# ==================================================================
#
# 每处错误都用「BUG N」注释标出了位置和错误类型。只改错的地方，别的不要动。
#
# 这一题有一个变量 db_password 是「敏感变量」，代码里故意不给默认值。
# 你手动运行前，先在终端里用环境变量把它传进去（这是真实项目传密码的标准做法）：
#
#   export TF_VAR_db_password='practice-only'
#
# 解释：Terraform 会自动读取名字叫 TF_VAR_<变量名> 的环境变量，
#       所以 TF_VAR_db_password 就是在给 var.db_password 赋值。
#       'practice-only' 是练习用的假密码，原样照抄即可。
#
# 改完后的期望结果（这些是要原样出现的文字，不是占位符）：
#   terraform -chdir=ex2-fix output -raw app_name      → shop-prod
#   terraform -chdir=ex2-fix output                    → 其中一行是 db_connection = <sensitive>
#   terraform -chdir=ex2-fix output -raw db_connection → postgres://app:practice-only@db.internal:5432/shop
#
# 写完后同样先 fmt，再 init / apply，最后 ./check.sh
# ==================================================================

terraform {
  required_version = ">= 1.5.0"
}

variable "app_name" {
  description = "应用名"
  type        = string
  default     = "shop"
}

variable "env" {
  description = "环境名"
  type        = string
  default     = "prod"
}

variable "db_password" {
  description = "数据库密码，通过环境变量 TF_VAR_db_password 传入"
  type        = string
  sensitive   = true
}

# BUG 1 在下一行：块的类型名写错了（定义局部值的块，名字是复数还是单数？）
locals {
  name_prefix = "${var.app_name}-${var.env}"
  db_user     = "app"
  db_host     = "db.internal"
}

resource "terraform_data" "app" {
  # BUG 2 在下一行：引用局部值时的前缀写错了（引用时是复数还是单数？）
  input = local.name_prefix
}

output "app_name" {
  description = "带环境后缀的应用名"
  value       = terraform_data.app.output
}

output "app_id" {
  description = "terraform_data 资源的 ID"
  # BUG 3 在下一行：引用了一个不存在的资源名（往上看，那个 resource 块的名字叫什么？）
  value = terraform_data.app.id
}

# BUG 4 在这个 output 块里：少了一个参数。
#        它的值里用到了敏感变量 var.db_password，Terraform 会拒绝把它当普通值输出。
output "db_connection" {
  description = "数据库连接串（含密码）"
  value       = "postgres://${local.db_user}:${var.db_password}@${local.db_host}:5432/${var.app_name}"
  sensitive   = true
}
