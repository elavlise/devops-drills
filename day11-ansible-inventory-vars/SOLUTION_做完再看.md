# Day 11 参考答案（做完再看）

---

## 练习 1

`ex1/inventory.ini` 中：

```ini
[prod_web]
web1
web2

[prod:children]
prod_web
prod_db
```

`ex1/group_vars/prod.yml`：

```yaml
---
app_env: prod
```

`ex1/host_vars/db1.yml`：

```yaml
---
db_role: primary
```

`ex1/patterns.txt`：

```
P1=prod:&web
P2=web:!prod
```

为什么这样写：
- `prod` 用 `:children` 由两个子组组成，而不是把 web1、web2、db1 再抄一遍。以后 prod_web 加一台机器，prod 自动包含它，不会漏。
- `app_env` 是 prod 组共同的属性，放 `group_vars/prod.yml`；`db_role` 只属于 db1，放 `host_vars/db1.yml`。check.sh 专门检查了 stg-web1 没有 app_env、web1 没有 db_role，就是在防止变量放错层。
- 模式：`prod:&web` = 两个组的交集 → web1、web2；`web:!prod` = web 去掉 prod → stg-web1。
- 「能跑但不规范」的捷径：P1 写成 `prod_web` 也能选中 web1、web2，但题目要求练交集写法，check.sh 会判失败。实际工作中，如果已经有现成的 `prod_web` 组，直接用它反而更清楚——交集写法用在没有现成组的场景，比如 `prod:&web` 在一个只有 `prod`、`web` 两个维度分组的 inventory 里。

---

## 练习 2

| BUG | 位置 | 错误 | 修法 |
|---|---|---|---|
| 1 | inventory.ini `web1 ansible_host = 10.0.1.11` | 行内变量等号两边有空格 | `web1 ansible_host=10.0.1.11` |
| 2 | inventory.ini `[prod:children]` 下的 `db1` | children 下写了主机名 | 改成组名 `db` |
| 3 | `host_vars/web-1.yml` | 文件名和主机名 `web1` 不一致，变量悄悄不生效 | `mv ex2/host_vars/web-1.yml ex2/host_vars/web1.yml` |
| 4 | `group_vars/web.yml` 的 `http_port=8080` | YAML 里写了 INI 语法 | `http_port: 8080` |

说明：
- BUG 1 和 BUG 2 在同一个文件里，Ansible 一次只报第一个解析错误。修完 1 再跑，才会看到 2 的报错 `includes undefined group 'db1'`。这是真实排障的常态：**一个一个修，修一个跑一次**。
- BUG 3 是今天最重要的一个：Ansible 不会报任何错。所以排查变量问题的第一条命令永远是 `ansible-inventory --host web1 --yaml`，看最终结果里有没有那个变量。
- BUG 4 的捷径写法：`http_port: "8080"` 能解析，但值变成字符串 `'8080'`。以后在模板里拿它做数字比较或者传给要求整数的模块参数时会出问题。check.sh 会判失败，并提示去掉引号。

---

## 练习 3

`ex3/inventory.yml`：

```yaml
---
all:
  children:
    web:
      hosts:
        stg-web1:
        prod-web1:
        prod-web2:
    db:
      hosts:
        prod-db1:
    staging:
      hosts:
        stg-web1:
    prod:
      hosts:
        prod-web1:
        prod-web2:
        prod-db1:
```

`ex3/group_vars/all.yml`（在已有两行下面加）：

```yaml
log_level: info
app_port: 8080
```

`ex3/group_vars/prod.yml`：

```yaml
---
env_name: prod
log_level: warn
```

`ex3/group_vars/staging.yml`：

```yaml
---
env_name: staging
```

`ex3/group_vars/db.yml`：

```yaml
---
app_port: 5432
```

`ex3/host_vars/prod-web2.yml`：

```yaml
---
log_level: debug
```

逐台推导（这就是优先级）：
- stg-web1：all（info, 8080）→ staging（env_name=staging）→ 结果 staging / info / 8080
- prod-web1：all → prod（env_name=prod，log_level 覆盖成 warn）→ prod / warn / 8080
- prod-web2：all → prod（warn）→ host_vars（debug 覆盖 warn）→ prod / debug / 8080
- prod-db1：all → prod（warn）→ db（app_port 覆盖成 5432）→ prod / warn / 5432

为什么这样放：
- 每个值只写一次，并且写在「最该放的那一层」。prod-web2 排障结束后，删掉 `host_vars/prod-web2.yml` 一个文件，它就自动回到 prod 的 warn，不用记得「原来是多少」。
- 捷径写法：给 4 台机器各建一个 host_vars 文件，把表格里的值全抄进去。结果完全一样，check.sh 会判失败（规则：只允许 prod-web2 有 host_vars）。代价：50 台机器就是 50 个文件，改一次 prod 的日志级别要改几十处，漏一处就是一次线上事故。
- 另一种捷径：在 inventory.yml 里用 `vars:` 直接写变量。能跑，但违反「inventory 只管机器和分组」的规矩，以后没法用 ansible-vault 单独加密某个组的变量文件。check.sh 会判失败。
- 注意 `db` 和 `prod` 是平级组，这里不冲突，是因为它们定义的是**不同**的变量（db 管 app_port，prod 管 env_name 和 log_level）。平级组如果定义同一个变量，结果取决于组名字母顺序，这种设计要避免。

---

## 面试题

### Q1：group_vars 和 host_vars 是什么？同一个变量在 all、某个组、某台主机里都定义了，最终用哪个？

**答：**
group_vars 和 host_vars 是和 inventory（或 playbook）放在同一目录下的两个目录，Ansible 按**文件名**自动匹配：`group_vars/<组名>.yml` 里的变量给这个组的所有主机，`host_vars/<主机名>.yml` 给单台主机，`group_vars/all.yml` 给所有主机。

优先级原则是**越具体越优先**：host_vars > 子组 group_vars > 父组 group_vars > all。所以通常把默认值放 all，把环境差异（prod/staging）放组变量，把个别机器的特例放 host_vars。

加分点：说出排查方法 `ansible-inventory --host <主机> --yaml` 看合并后的最终值；说出完整优先级里命令行 `-e` 永远最高。

### Q2：静态 inventory 和动态 inventory 有什么区别？在云上为什么常用动态 inventory？

**答：**
静态 inventory 就是今天写的 INI/YAML 文件，机器列表是手写的。动态 inventory 是一个 inventory 插件（比如 `azure.azcollection.azure_rm`、`amazon.aws.aws_ec2`），每次运行时调用云 API 实时查出有哪些虚拟机，并可以**按标签、资源组、地域自动分组**（例如带 `env=prod` 标签的 VM 自动进 prod 组）。

云上机器会被自动伸缩创建和删除、IP 会变，手写清单一定会过时，漏一台就是漏打一台补丁。动态 inventory 让「机器列表」以云平台为唯一真相来源。

加分点：动态 inventory 照样能配合 group_vars 使用——插件生成的组名（比如 `env_prod`）对应 `group_vars/env_prod.yml`，所以今天学的变量分层在动态 inventory 里完全通用。
