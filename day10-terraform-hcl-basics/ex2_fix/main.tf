# 练习 2：改错（一共 4 处错误，每处都在注释里标了位置和错误类型）
#
# 这段配置本来想做的事：
#   1. 用 random_pet 生成一个「形容词-名词」形式的服务器名，比如 brave-otter
#   2. 用 local_file 把它写进 inventory.txt，内容正好一行：
#        server=<刚才生成的名字>
#      末尾带换行，权限 0644
#
# 做法：一处一处改，每改一处就在本目录跑一次
#   terraform init && terraform validate
# 看报错怎么变。全部改完后 terraform fmt，再回上一级运行 ./check.sh 2
# 不要改 terraform { ... } 这一块。

# ---- 照抄即可，Terraform 第 6 课详讲 ----
terraform {
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}
# ------------------------------------------

resource "random_pet" "server" {
  # 错误 1 在下一行（错误类型：赋值符号写错了）
  length    = 2
  separator = "-"
}

# 错误 2 在下一行（错误类型：资源类型名拼错了，provider 里没有这个类型）
resource "local_file" "inventory" {
  # 错误 3 在下一行（错误类型：字符串用错了引号）
  filename = "${path.module}/inventory.txt"

  # 错误 4 在下一行（错误类型：引用没有生效 —— 现在写进文件的是字面文字，而不是生成的名字）
  content = "server=${random_pet.server.id}\n"

  file_permission = "0644"
}
