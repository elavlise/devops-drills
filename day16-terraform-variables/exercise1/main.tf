# 练习 1：填空 —— 声明 5 个变量的类型和默认值，并在 content 里引用变量
#
# 要求：
#   TODO(1)~TODO(5)：每个变量补 2 行：type = ... 和 default = ...
#   TODO(6)~TODO(8)：把 content 里的 __TODO_6__ / __TODO_7__ / __TODO_8__
#                    替换成正确的插值 ${...}
#
# 完成后，terraform apply 生成的 out/app.conf 必须正好是：
#   app=web
#   replicas=2
#   debug=false
#   first_port=80
#   owner=platform-team
#   db=db.internal:5432
#
# 另外检查器会故意传错类型的值（比如 replicas=abc），
# 只有你把 type 写对了，Terraform 才会拒绝它。所以 type 不能偷懒写成 string。

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

variable "app_name" {
  description = "应用名"
  # TODO(1): 类型是字符串，默认值 "web"
  type    = string
  default = "web"
}

variable "replicas" {
  description = "副本数"
  # TODO(2): 类型是数字，默认值 2
  type    = number
  default = 2
}

variable "debug" {
  description = "是否开启调试模式"
  # TODO(3): 类型是布尔，默认值 false
  type    = bool
  default = false
}

variable "ports" {
  description = "对外端口列表"
  # TODO(4): 类型是「数字列表」，默认值 [80, 443]
  type    = list(number)
  default = [80, 443]
}

variable "tags" {
  description = "资源标签"
  # TODO(5): 类型是「值为字符串的 map」，默认值里有两个键：
  #          owner = "platform-team"，env = "dev"
  type = map(string)
  default = {
    owner = "platform-team"
    env   = "dev"
  }
}

variable "db" {
  description = "数据库连接信息（这个已经写好了，照着看 object 的写法）"
  type = object({
    host = string
    port = number
  })
  default = {
    host = "db.internal"
    port = 5432
  }
}

resource "local_file" "config" {
  filename = "${path.module}/out/app.conf"

  # TODO(6): __TODO_6__ 换成 ports 列表的第一个元素
  # TODO(7): __TODO_7__ 换成 tags 里 owner 这个键的值
  # TODO(8): __TODO_8__ 换成 db 的 host 和 port，中间用冒号连接（提示：这里需要两个插值）
  content = "app=${var.app_name}\nreplicas=${var.replicas}\ndebug=${var.debug}\nfirst_port=${var.ports[0]}\nowner=${var.tags["owner"]}\ndb=${var.db.host}:${var.db.port}\n"
}
