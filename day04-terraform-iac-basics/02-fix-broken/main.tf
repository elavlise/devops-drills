
# =====================================================================
# 练习 2：修好一份「同事写坏了」的配置
#
# 目标：terraform apply 之后，在【本目录】下生成 output/app.conf，内容恰好两行：
#     env=dev
#     port=8080
#   （port=8080 后面也要有换行符，即文件以换行结尾）
#   - 文件权限必须是 0640（owner 读写，group 只读，其他人无权限）
#   - Terraform 自动创建的 output 目录权限必须是 0750
#   - 首次 plan 必须恰好是：Plan: 1 to add, 0 to change, 0 to destroy.
#
# 下面的配置一共有 8 处问题：拼写错误、属性名错误、路径错误、内容错误、
# 权限错误、缺少属性、格式不规范……
#
# 修法：不要一口气全改。每改一处就跑一次
#     terraform init   （provider 写错时这里就会报错）
#     terraform validate（资源类型/属性名写错时这里报错）
# 认真读报错信息——读懂 Terraform 的报错，是今天最值钱的技能之一。
# 全部改完后 terraform fmt，删掉第一行 "# I AM NOT DONE"，运行 ./check.sh 2
# =====================================================================

terraform {
  required_version = ">= 1.6.0"
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

resource "local_file" "app_conf" {
  filename             = "${path.module}/output/app.conf"
  content              = "env=dev\nport=8080\n"
  file_permission      = "0640"
  directory_permission = "0750"
}
