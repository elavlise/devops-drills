# terraform.tfvars 会被 Terraform 自动读取，不用加任何参数

# BUG 4（值的类型错误）：instance_count 声明的类型是 number，
#        这里给的却是一个无法转换成数字的字符串。改成数字 3。
instance_count = 3
