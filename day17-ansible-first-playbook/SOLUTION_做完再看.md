# Day 17 参考答案（做完、check.sh 跑过再看）

---

## 练习 1：ex1_fill.yml

```yaml
---
- name: Day17 ex1 - basic modules
  hosts: web

  tasks:
    - name: Install tree
      ansible.builtin.package:
        name: tree
        state: present

    - name: Create /opt/drills
      ansible.builtin.file:
        path: /opt/drills
        state: directory
        mode: "0755"

    - name: Write /etc/motd
      ansible.builtin.copy:
        dest: /etc/motd
        content: "Managed by Ansible - Day17\n"
        mode: "0644"
```

为什么这样写：

- `hosts: web`：写组名而不是 `day17-web` 这种单台主机名。以后组里加机器，playbook 一个字都不用改。
- `state: present` 而不是 `latest`：present 只保证「装了」，不会顺手升级。`latest` 这里也能通过 check.sh（第二次跑同样 changed=0），但生产上会造成不受控的升级，ansible-lint 的 `package-latest` 规则也会报。
- `content` 必须用**双引号**，`\n` 才是换行符。写成单引号 `'Managed by Ansible - Day17\n'`，文件里会出现字面的 `\n` 两个字符，check.sh 会报内容不对。不写 `\n`，check.sh 会报「末尾没有换行符」。

能跑但不规范的写法：

- `mode: 0755`（不加引号但有前导 0）：结果权限是对的，因为 YAML 1.1 把 0 开头的数字当八进制。但它依赖 YAML 的隐式规则，ansible-lint 会报 `yaml[octal-values]`，**本课 check.sh 判失败**。

---

## 练习 2：ex2_fix.yml（4 处修改）

```yaml
    - name: Install jq
      ansible.builtin.package:          # 错误 1：packages → package
        name: jq
        state: present

    - name: Create /etc/day17
      ansible.builtin.file:
        path: /etc/day17
        state: directory                # 错误 2：dir → directory
        mode: "0755"

    - name: Copy app.conf
      ansible.builtin.copy:
        src: files/app.conf
        dest: /etc/day17/app.conf       # 错误 3：dest 和 mode 往右缩进 2 格，成为 copy 的参数
        mode: "0644"

    - name: Create secrets dir
      ansible.builtin.file:
        path: /etc/day17/secrets
        state: directory
        mode: "0700"                    # 错误 4：700 → "0700"
```

逐个说明：

1. **模块名拼错**：报 `couldn't resolve module/action`。拼写对了但集合没装，也是同一个报错，所以先核对拼写，再查集合是否已安装。
2. **state 取值**：file 模块的 state 只有 `absent / directory / file / hard / link / touch`。这类错误 `--syntax-check` 查不出来，要运行时才报。
3. **缩进**：`dest`、`mode` 和 `ansible.builtin.copy` 对齐时，Ansible 把它们当成 task 的关键字，以为你在一个 task 里调用了 `copy` 和 `dest` 两个模块，报 `conflicting action statements`。
4. **mode**：`700` 被 YAML 解析成十进制整数 700，等于八进制 1274，目录实际权限变成 `1274`（带 sticky 位，组用户反而有读写权限）。最危险的是它**不报错**。安全相关的目录（放密钥、证书的）权限写错，就是一条合规审计问题。

---

## 练习 3：ex3_site.yml

```yaml
---
- name: Day17 ex3 - static site
  hosts: web

  tasks:
    - name: Install nginx
      ansible.builtin.package:
        name: nginx
        state: present

    - name: Create web root
      ansible.builtin.file:
        path: /var/www/day17
        state: directory
        mode: "0755"

    - name: Copy index.html
      ansible.builtin.copy:
        src: files/index.html
        dest: /var/www/day17/index.html
        mode: "0644"

    - name: Copy site config
      ansible.builtin.copy:
        src: files/day17.conf
        dest: /etc/nginx/sites-available/day17.conf
        mode: "0644"

    - name: Enable site
      ansible.builtin.file:
        path: /etc/nginx/sites-enabled/day17.conf
        src: /etc/nginx/sites-available/day17.conf
        state: link

    - name: Disable default site
      ansible.builtin.file:
        path: /etc/nginx/sites-enabled/default
        state: absent
```

为什么这样写：

- **顺序有讲究**：先装 nginx（它会创建 `/etc/nginx/sites-available` 等目录），再放配置；先放 `sites-available/day17.conf`，再建指向它的链接。反过来，链接指向的文件还不存在，file 模块会报 `src file does not exist`。
- **sites-available + sites-enabled 软链接** 是 Debian/Ubuntu 上 nginx 的标准做法：配置文件统一放在 available 里，想启用就建链接，想停用就删链接，配置文件本身不用动。今天的「Enable site / Disable default site」两个 task 就是这个模式。
- **删默认站点用 `state: absent`**：文件在就删，不在就显示 ok，天然幂等。
- 软链接**不写 mode**：Linux 上软链接本身的权限没有意义，访问时检查的是它指向的文件的权限。

能跑但不规范的写法（以及 check.sh 的判定）：

| 写法 | 问题 | check.sh |
|---|---|---|
| `ansible.builtin.command: ln -s /etc/nginx/sites-available/day17.conf /etc/nginx/sites-enabled/day17.conf` | 第二次跑时链接已存在，`ln` 报 `File exists`，playbook 直接失败 | 判失败（静态规则禁用 command，第二次运行也会失败） |
| `ansible.builtin.command: rm -f /etc/nginx/sites-enabled/default` | 不会报错，但每次都显示 changed，看不出机器到底有没有变化 | 判失败（静态规则 + 第二次 changed=1） |
| path/src 写反后，加 `force: true` 来绕过 `src file does not exist` | 更糟：它会把 `sites-available/day17.conf` 这个真配置文件**替换成**一个指向不存在路径的坏链接，配置直接丢了 | 判失败（链接检查、页面访问都不通过，第二次运行也不幂等） |
| 不写 mode | 权限由执行环境的 umask 决定，不同机器结果不同。本课容器里实测：目录变成 777、文件变成 666，任何人可写 | 判失败（实际权限和要求不符）；ansible-lint 的 `risky-file-permissions` 也会报 |

真实工作中还差一步：配置改了要 reload nginx。这需要 **handlers**（第 6 课），今天 check.sh 用手动启动代替。

---

## 面试题

### Q1：Ansible 里 play、task、module 分别是什么？playbook 的执行顺序是怎样的？

**参考回答：**
module 是真正干活的单元，比如 `package` 装包、`copy` 放文件、`file` 管目录和权限，它们被推送到目标机上用 Python 执行。task 是对一个 module 的一次调用加上参数，描述一个期望状态。play 把一组 task 绑定到一组主机上（`hosts:`）。playbook 是一个 YAML 文件，里面有一个或多个 play。

执行顺序：play 从上到下执行；在一个 play 里，**每个 task 先在所有目标主机上并行执行完（并发数默认是 forks=5），再进入下一个 task**。某台主机上某个 task 失败了，这台主机后面的 task 就不再执行，其他主机继续。

加分点：说出 Ansible 是 agentless 的（走 SSH，目标机只需要 Python），以及 playbook 是声明式的，描述的是「期望状态」而不是「执行步骤」，所以天然支持重复执行。

### Q2：copy 模块的 `src` 和 `content` 有什么区别？什么时候用 copy，什么时候用 template？

**参考回答：**
`src` 把控制端上的一个文件原样拷到目标机，相对路径会先在 playbook 旁边的 `files/` 目录里找；`content` 把写在 playbook 里的字符串作为文件内容，适合一两行的小文件。两者只能用一个。copy 会先比较校验和，内容和权限都没变就不动文件，所以是幂等的。

文件内容**对所有主机都一样**时用 copy；内容需要**随主机或环境变化**时（比如端口号、主机名、内存大小按机器不同），用 template，它用 Jinja2 把变量渲染进文件（第 7 课会讲）。

加分点：配置文件放进 `files/` 或 `templates/` 并纳入 git，任何改动都能 review 和回滚；同时显式写 `mode`，避免权限依赖目标机的 umask。
