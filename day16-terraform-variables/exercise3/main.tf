# 练习 3：骨架 —— 给 3 个变量写 validation，再写一个 prod.tfvars
#
# 背景：这是团队共用的配置模板。没人想在凌晨 3 点发现有人把 environment
# 写成了 "Prod"、把副本数写成了 0。你的任务是让 Terraform 在 plan 阶段
# 就把这些错误值拦下来。
#
# 要求：
#   TODO(1) environment 只能是 "dev"、"staging"、"prod" 三者之一（区分大小写）
#   TODO(2) replicas 必须在 1 到 10 之间（含 1 和 10）
#   TODO(3) app_name 长度 3 到 20 个字符（含两端），并且必须全部是小写
#           （提示：一个字符串「全部小写」等价于：它等于 lower(它自己)）
#   TODO(4) 在本目录新建 prod.tfvars，三个变量分别是：
#           environment = "prod"，replicas = 3，app_name = "shop-api"
#
# 每个变量至少一个 validation 块；每个块都要有 condition 和 error_message。
# error_message 用英文写，大写字母开头、句号结尾（原因见 README）。
#
# 验收（check.sh 会逐条跑）：
#   用 dev.tfvars 和 prod.tfvars 都能 apply 成功，生成内容正确
#   以下值必须被拦下（plan 失败）：
#     environment=test、environment=Prod、replicas=0、replicas=11、
#     app_name=ab、app_name=Shop-api、app_name=a-very-long-application-name
#   以下边界值必须放行：replicas=10、app_name=abc、environment=staging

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
  description = "部署环境：dev / staging / prod"
  type        = string

  # TODO(1): 在这里写 validation 块
  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "Environment must be one of: dev, staging, prod."
  }
}

variable "replicas" {
  description = "副本数：1 到 10"
  type        = number

  # TODO(2): 在这里写 validation 块
  validation {
    condition     = var.replicas >= 1 && var.replicas <= 10
    error_message = "Replicas must be 1 to 10."
  }
}

variable "app_name" {
  description = "应用名：3 到 20 个字符，全部小写"
  type        = string

  # TODO(3): 在这里写 validation 块
  validation {
    condition     = length(var.app_name) >= 3 && length(var.app_name) <= 20
    error_message = "App name must be 3 to 20 characters long."
  }
  validation {
    condition     = var.app_name == lower(var.app_name)
    error_message = "App name must be all lowercase."
  }
}

resource "local_file" "summary" {
  filename = "${path.module}/out/${var.environment}.txt"
  content  = "app=${var.app_name}\nenv=${var.environment}\nreplicas=${var.replicas}\n"
}
