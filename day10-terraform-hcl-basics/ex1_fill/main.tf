# 练习 1：填空（每个 TODO 只写 1 行）
#
# 目标：apply 之后，这个目录里出现两个文件：
#   hello.txt  内容正好是一行  Hello, HCL!  （末尾带换行），权限 0644
#   copy.txt   内容和 hello.txt 完全一样，权限 0644
#
# 规则：
#   - copy.txt 的内容必须「引用」hello 资源的 content 属性，不准把文字再抄一遍。
#   - 写完先在本目录运行 terraform fmt，再回上一级运行 ./check.sh 1
#   - 不要改 terraform { ... } 这一块。

# ---- 照抄即可，Terraform 第 6 课详讲：声明用哪个 provider、什么版本 ----
terraform {
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}
# ---------------------------------------------------------------------

# TODO 1：写出 resource 块的开头一行。
#         资源类型是 local_file，本地名字是 hello，行尾是左花括号。
resource "local_file" "hello" {

  # TODO 2：filename 参数 —— 文件放在本模块目录下，名字 hello.txt（用 path.module）
  filename = "${path.module}/hello.txt"
  # TODO 3：content 参数 —— 内容是 Hello, HCL! 加一个换行符
  content = "Hello, HCL!\n"
  # TODO 4：file_permission 参数 —— 0644（注意：它是字符串，不是数字）
  file_permission = "0644"
}

resource "local_file" "copy" {
  filename = "${path.module}/copy.txt"

  # TODO 5：content 参数 —— 引用上面 hello 资源的 content 属性（格式：类型.名字.属性）
  content         = local_file.hello.content
  file_permission = "0644"
}
