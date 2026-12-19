# 练习 2：改错 —— 本文件有 3 处错误，terraform.tfvars 里还有 1 处，共 4 处
#
# 每处错误上方都有 BUG 标记和错误类型提示。修好后：
#   1. terraform validate 通过
#   2. terraform apply 生成的 out/env.txt 必须正好是：
#        environment=dev
#        instance_count=3
#        allowed_cidrs=10.0.0.0/8,192.168.0.0/16
#   3. 检查器会传 environment=test，你的 validation 必须拦住它
#
# 只改 BUG 标记下面那一行，不要删 validation，不要改别的。

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

variable "environment" {
  description = "部署环境"
  # BUG 1（类型写法错误）：类型关键字是 Terraform 的关键字，不是字符串
  type    = string
  default = "dev"

  validation {
    # BUG 2（引用错误）：在 HCL 里，变量必须带前缀才能引用，哪怕是在它自己的 validation 里
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "Environment must be one of: dev, staging, prod."
  }
}

variable "instance_count" {
  description = "实例数量（值由 terraform.tfvars 提供）"
  type        = number

  validation {
    condition     = var.instance_count >= 1 && var.instance_count <= 5
    error_message = "Instance count must be between 1 and 5."
  }
}

variable "allowed_cidrs" {
  description = "允许访问的网段，应当包含 10.0.0.0/8 和 192.168.0.0/16 两个"
  # BUG 3（默认值与类型不匹配）：type 说的是「字符串列表」，默认值却不是列表
  type    = list(string)
  default = ["10.0.0.0/8", "192.168.0.0/16"]
}

resource "local_file" "env" {
  filename = "${path.module}/out/env.txt"
  content  = "environment=${var.environment}\ninstance_count=${var.instance_count}\nallowed_cidrs=${join(",", var.allowed_cidrs)}\n"
}
