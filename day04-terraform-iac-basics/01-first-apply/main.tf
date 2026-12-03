
# =====================================================================
# 练习 1：第一次走完 init → plan → apply → destroy 全流程
#
# 要求：
#   1. 在下面 terraform 块的 required_providers 里声明 local provider：
#        - source  必须是 "hashicorp/local"
#        - version 必须是 "~> 2.5"
#   2. 写一个 local_file 资源，资源名（第二个标签）叫 hello：
#        - filename：本目录下的 hello.txt。
#          必须用 path.module 拼路径，禁止写 /Users/... 这种绝对路径。
#        - content ：Hello, Terraform!  后面紧跟一个换行符（\n）。
#          文件内容必须一个字节都不差，包括大小写、逗号、感叹号和结尾换行。
#   3. 写完后运行 terraform fmt 让格式标准化。
#   4. 删掉本文件第一行的 "# I AM NOT DONE"，然后在课程目录运行 ./check.sh 1
#
# 建议手动走一遍（在本目录里）：
#   terraform init      → 看看多出了什么文件/目录
#   terraform plan      → 读懂 + 号和 "Plan: 1 to add"
#   terraform apply     → 输入 yes，然后 cat hello.txt
#   terraform plan      → 应该显示 No changes（这就是幂等）
#   terraform destroy   → 输入 yes，hello.txt 应该消失
# =====================================================================

terraform {
  required_version = ">= 1.6.0"

  required_providers {
    # TODO: 在这里声明 local provider（写法见 README「2. provider」）
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

# TODO: 在这里写 resource "local_file" "hello" { ... }
resource "local_file" "hello" {
  filename = "${path.module}/hello.txt"
  content  = "Hello, Terraform!\n"
}
