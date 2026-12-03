
# =====================================================================
# 练习 3（小实战）：用 Terraform 管理一个运维目录，并亲手制造一次「漂移」
#
# 场景：团队约定，每个服务仓库里都要有一个 ops/ 目录，里面放说明文件和负责人文件，
#       而且这两个文件只能由 Terraform 生成，谁手改了，下次 plan 必须能发现。
#
# 要求（全部从零手写，这个文件里除了注释什么都没有）：
#   1. terraform 块：
#        - required_version = ">= 1.6.0"
#        - local provider：source "hashicorp/local"，version "~> 2.5"
#   2. resource "local_file" "readme"
#        - 路径：本目录下 ops/README.txt（用 path.module）
#        - 内容：This directory is managed by Terraform. Do not edit by hand.
#          （结尾带换行符）
#        - file_permission = "0644"，directory_permission = "0755"
#   3. resource "local_file" "owner"
#        - 路径：本目录下 ops/owner.txt（用 path.module）
#        - 内容：owner=platform-team （结尾带换行符）
#        - file_permission = "0644"，directory_permission = "0755"
#   4. 首次 plan 必须恰好是：Plan: 2 to add, 0 to change, 0 to destroy.
#   5. 补全【课程根目录】的 .gitignore（打开它，按里面的 TODO 写）。
#      这也是练习 3 的一部分，check.sh 会检查。
#
# 写完后，亲手做一次漂移实验（check.sh 也会自动做一遍）：
#   terraform apply
#   echo "owner=hacker" > ops/owner.txt     ← 模拟有人手改
#   terraform plan                          ← 看 Terraform 说什么？几个要加？
#   terraform apply                         ← 改回来
#   cat ops/owner.txt
#   terraform destroy
#
# 做完删掉第一行 "# I AM NOT DONE"，运行 ./check.sh 3
# =====================================================================

# TODO: terraform 块
terraform {                     # ① 设置块：对 Terraform 本身的要求
  required_version = ">= 1.6.0" #    Terraform CLI 版本必须 >= 1.6.0

  required_providers {            # ② 本项目要用哪些 provider
    local = {                     #    本地名字叫 local
      source  = "hashicorp/local" #    从 registry 的 hashicorp/local 下载
      version = "~> 2.5"          #    版本 >= 2.5.0 且 < 3.0.0
    }
  }
}

# TODO: resource "local_file" "readme"
resource "local_file" "readme" {                                                          # ③ 资源块：资源类型 "local_file"，资源名 "hello"
  filename             = "${path.module}/ops/README.txt"                                  #    参数：文件路径
  content              = "This directory is managed by Terraform. Do not edit by hand.\n" #    参数：文件内容
  file_permission      = "0644"
  directory_permission = "0755"
}
# TODO: resource "local_file" "owner"
resource "local_file" "owner" {                         # ③ 资源块：资源类型 "local_file"，资源名 "hello"
  filename             = "${path.module}/ops/owner.txt" #    参数：文件路径
  content              = "owner=platform-team\n"        #    参数：文件内容
  file_permission      = "0644"
  directory_permission = "0755"
}
