# 练习 3：按骨架补全（你要手写约 12–15 行）
#
# 场景：给一个开发环境的小服务生成配置文件和一份运维手册。
# 端口和应用名都用随机值，但两个文件里的端口必须是同一个数。
#
# apply 之后，本目录要出现：
#
#   app.conf   正好 3 行，权限 0640（组内可读、其他人不可读 —— 配置文件以后可能放密码）
#              app_name=<random_pet 生成的名字>
#              port=<random_integer 生成的端口>
#              env=dev
#
#   RUNBOOK.txt  正好 1 行，权限 0644
#              check: curl http://localhost:<同一个端口>/health
#
# 要求：
#   - 端口范围 8000 到 8999（两端都包含）。
#   - 应用名以 app 开头，形如 app-brave-otter（random_pet 有个参数能加前缀，README 里讲了）。
#   - app.conf 的 content 用 heredoc（<<-EOT ... EOT）写，不要用一堆 \n 拼。
#   - 端口在两个文件里都必须「引用」random_integer 资源，不准写死数字。
#     random_integer 的哪个属性是生成的数字？README 里讲了，也可以去 Terraform Registry 文档查。
#   - 等号两边不要加空格：app_name=xxx，不是 app_name = xxx。
#
# 写完先 terraform fmt，再回上一级运行 ./check.sh 3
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

resource "random_integer" "port" {
  # TODO：两个参数，设定端口范围
  max = 8999
  min = 8000
}

resource "random_pet" "app" {
  # TODO：两个参数 —— 名字由 2 个单词组成，并加上前缀 app
  length = 2
  prefix = "app"
}

resource "local_file" "app_conf" {
  # TODO：filename —— 本模块目录下的 app.conf
  filename = "${path.module}/app.conf"
  # TODO：file_permission —— 0640
  file_permission = "0640"

  # TODO：content —— 用 heredoc 写出上面要求的 3 行，名字和端口用 ${...} 插值引用
  content = <<-EOT
    app_name=${random_pet.app.id}
    port=${random_integer.port.result}
    env=dev
  EOT
}

resource "local_file" "runbook" {
  # TODO：filename —— 本模块目录下的 RUNBOOK.txt
  filename = "${path.module}/RUNBOOK.txt"
  # TODO：file_permission —— 0644
  file_permission = "0644"
  # TODO：content —— 上面要求的那 1 行，末尾带换行（这里一行就够，用普通字符串加 \n 即可）
  content = "check: curl http://localhost:${random_integer.port.result}/health\n"
}
