# ==================================================================
# 练习 1（填空）：用 locals 拼一个名字，再用 output 把值「交出去」
# ==================================================================
#
# 你要做的事（一共 3 个 TODO，每个只写 1–2 行）：
#
#   TODO 1：在 locals 块里定义一个叫 name_prefix 的值。
#           它 = var.app_name 的值 + 一个短横线 - + var.env 的值。
#           · 默认情况下（不传任何 -var），结果必须正好是：billing-dev
#           · 运行时传 -var env=prod，结果必须正好是：billing-prod
#           → 所以不许写死 "billing-dev"，必须用 "${...}" 插值去引用两个变量。
#
#   TODO 2：在 output "name_prefix" 块里写两行：
#           description（随便写一句中文说明，带引号）
#           value（值是上面那个 local，注意引用时写 local. 不是 locals.）
#
#   TODO 3：在 output "app_id" 块里写两行：
#           description（一句说明）
#           value（值是下面 terraform_data.app 这个资源的 id 属性）
#
# 写完后（在 day22 文件夹里）：
#   terraform -chdir=ex1-outputs fmt          ← 自动对齐等号，否则 check 会判 fmt 失败
#   terraform -chdir=ex1-outputs init
#   terraform -chdir=ex1-outputs apply
#   terraform -chdir=ex1-outputs output -raw name_prefix   ← 应该打印 billing-dev
#
# 最后统一跑：./check.sh
# ==================================================================

terraform {
  required_version = ">= 1.5.0"
}

variable "app_name" {
  description = "应用名"
  type        = string
  default     = "billing"
}

variable "env" {
  description = "环境名，比如 dev 或 prod"
  type        = string
  default     = "dev"
}

locals {
  # TODO 1：在这一行写 name_prefix = ...
  name_prefix = "${var.app_name}-${var.env}"
}

# terraform_data 是 Terraform 自带的「空壳资源」：它什么都不创建，
# 只是把 input 的值存进 state。用它练习 output，不用下载任何 provider。
resource "terraform_data" "app" {
  input = local.name_prefix
}

output "name_prefix" {
  # TODO 2：写 description 和 value 两行
  description = "随便写一句中文说明，带引号"
  value       = local.name_prefix
}

output "app_id" {
  # TODO 3：写 description 和 value 两行
  description = "一句说明"
  value       = terraform_data.app.id
}
