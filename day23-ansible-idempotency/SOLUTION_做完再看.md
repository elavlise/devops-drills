# Day 23 参考答案（自己做完、check.sh 跑过之后再看）

---

## 练习 1

5 处 TODO 依次替换成：

```yaml
        state: directory          # TODO(1)
        mode: "0644"              # TODO(2)
        create: true              # TODO(3)
        regexp: "^MAX_CONN="      # TODO(4)
        line: "MAX_CONN=100"      # TODO(5)
```

`state: directory` 写成 `state: "directory"` 也完全一样，YAML 里两者都是字符串。

为什么这样写：

- `state: directory` 是声明「这里必须是目录」，已经是就报 ok，所以第二次 changed=0。
- `regexp` 写到 `=` 为止，匹配的是「不管当前值是多少的 MAX_CONN 那一行」，所以检查器把它改成 `MAX_CONN=10` 后再跑，会原地改回 100，`DEBUG=false` 不受影响，changed 正好是 1。
- `regexp` 加 `^`：只匹配行首，避免误伤 `# MAX_CONN=...` 这样的注释行。

能跑但不规范的写法：

- `regexp: "MAX_CONN="`（不加 `^`）：今天的检查能通过，但真实配置文件里只要有一行注释提到 MAX_CONN，就会被改掉。生产环境别这样写。
- `regexp: "^MAX_CONN=100"`：前两次运行能过，**漂移测试会判失败**（文件里出现两行 MAX_CONN）。

---

## 练习 2

完整改好的 tasks 部分：

```yaml
  tasks:
    - name: Create logs directory
      ansible.builtin.file:
        path: "{{ playbook_dir }}/sandbox/ex2/logs"
        state: directory
        mode: "0755"

    - name: Set log level in app.env
      ansible.builtin.lineinfile:
        path: "{{ playbook_dir }}/sandbox/ex2/app.env"
        regexp: "^LOG_LEVEL="
        line: "LOG_LEVEL=info"
        create: true
        mode: "0644"

    - name: Show OS kernel name (read-only check)
      ansible.builtin.command: uname -s
      changed_when: false

    - name: Generate deploy key (one-time init)
      ansible.builtin.command:
        cmd: ssh-keygen -t ed25519 -N "" -q -f "{{ playbook_dir }}/sandbox/ex2/deploy_key"
        creates: "{{ playbook_dir }}/sandbox/ex2/deploy_key"
```

逐个解释：

- **BUG 1**：`file` 的 `state: directory` 会连父目录 `sandbox/ex2` 一起建（等于 `mkdir -p`），而且已存在就报 ok。原来的 `shell: mkdir -p` 虽然第二次不报错，但每次都报 changed，等于「谎报」。
- **BUG 2**：`>>` 每跑一次追加一行。lineinfile + `regexp: "^LOG_LEVEL="` 保证只有一行，而且有人改成 `LOG_LEVEL=debug` 时能原地改回来（检查器的第 3 次运行测的就是这个）。
- **BUG 3**：`uname -s` 只是查看，加 `changed_when: false` 让它如实报告「没改东西」。
- **BUG 4**：`creates:` 指向私钥文件，文件已存在就跳过。不加的话第二次运行 ssh-keygen 会问 `Overwrite (y/n)?`，Ansible 没有输入可给，task 失败。

能跑但不规范的写法（都要点名）：

- `ansible.builtin.shell: grep -q '^LOG_LEVEL=info' app.env || echo "LOG_LEVEL=info" >> app.env`：这是很多人从 bash 带过来的「手搓幂等」。文件内容确实不会重复，但：① 每次都报 changed；② 有人改成 `LOG_LEVEL=debug` 时它会再追加一行 info，文件里一行 debug 一行 info，程序读哪个看运气。**检查器会判失败**（文件里出现 shell 模块）。
- `shell: mkdir -p ...` 后面加 `changed_when: false`：第二次 changed=0，看起来过了，但第一次真的建了目录却报「没改」，是在撒谎。**检查器会判失败**（禁止 shell）。
- BUG 4 用 `ssh-keygen ... <<< y` 强制覆盖：每次运行都换一把新密钥，所有已经部署了旧公钥的地方全部失效。这是事故，不是写法问题。
- 补充一个生产级选项：生成 SSH 密钥其实有专门的模块 `community.crypto.openssh_keypair`（天生幂等）。它在 community.crypto 集合里，今天不要求。原则不变：**有专门模块先用模块，command + creates 是没有模块时的退路。**

---

## 练习 3

```yaml
  tasks:
    - name: Ensure site directory exists
      ansible.builtin.file:
        path: "{{ playbook_dir }}/sandbox/ex3/site"
        state: directory
        mode: "0755"

    - name: Deploy index.html
      ansible.builtin.copy:
        src: index.html
        dest: "{{ playbook_dir }}/sandbox/ex3/site/index.html"
        mode: "0644"

    - name: Ensure listen port is 8080
      ansible.builtin.lineinfile:
        path: "{{ playbook_dir }}/sandbox/ex3/site/site.conf"
        regexp: "^listen="
        line: "listen=8080"
        create: true
        mode: "0644"

    - name: List site directory (read-only)
      ansible.builtin.command: ls -l "{{ playbook_dir }}/sandbox/ex3/site"
      changed_when: false
```

为什么这样写：

- 第一次运行 changed=3：建目录、复制网页、写 site.conf。ls 是只读的，不算。
- 第二次 changed=0：file 发现目录已存在；copy 比对校验和一致；lineinfile 发现那一行已经是 `listen=8080`；ls 被 `changed_when: false` 标成不改东西。
- 漂移后 changed=2：只有被删的 index.html（copy 重新复制）和被改的 listen 行（lineinfile 原地改回）报 changed，`workers=4` 那行 lineinfile 根本不碰。
- **site.conf 为什么用 lineinfile 而不是 copy 整个文件：** 用 copy 写死 `listen=8080`，漂移测试时会把别人加的 `workers=4` 一起抹掉。两种思路在工作中都存在：「这个文件完全归我管」→ 用 copy（或第 7 课的 template）；「这个文件里只有某几行归我管」→ 用 lineinfile。今天的需求是后者。

能跑但不规范的写法：

- 给 copy/lineinfile 加 `changed_when: false` 让数字好看：**检查器会判失败**（changed_when 只允许出现 1 次），而且这是在掩盖真实变更。
- `ansible.builtin.shell: ls -l ...`：结果一样，但 ls 不需要管道/重定向，用 shell 毫无理由地多了注入风险。**检查器会判失败**（禁止 shell）。
- 路径写成 `sandbox/ex3/site`（相对路径、不带 `{{ playbook_dir }}`）：模块在目标机上执行时的「当前目录」不一定是你以为的那个，同一份 playbook 换个目录运行就写到别处去了。别用相对路径做 dest/path。

---

## 面试题

### Q1：什么是幂等性？为什么 Ansible 强调它？你怎么验证一份 playbook 是幂等的？

**答：** 幂等性是指同一个操作执行一次和执行多次，最终结果相同，而且第二次起不再产生变更。Ansible 强调它有三个原因：

1. **可以放心重跑。** 部署中途失败了，修完直接重跑整份 playbook，已完成的步骤会报 ok 跳过，不会重复执行造成破坏。
2. **自动纠正配置漂移。** 定期跑一遍 playbook，被手动改过的地方会被改回来，而且 changed 的报告精确指出了哪里被改过，可以直接当审计信息用。
3. **changed 是有意义的信号。** 只有真正改了东西才报 changed，handlers（第 6 课）才能可靠地「只在配置变了时重启服务」。

验证方法：**连跑两次，第二次 PLAY RECAP 必须 changed=0。** 在 CI 里这叫 idempotence test，Molecule 这类 Ansible 测试框架默认就有这一步。

### Q2：command 和 shell 模块有什么区别？用它们时怎么保证幂等？

**答：** command 直接执行程序，不经过 shell，所以不支持管道、重定向、`&&`、环境变量展开，但也没有 shell 注入风险；shell 把命令交给 `/bin/sh`，支持这些特性，代价是注入风险。优先级是：**专门模块 > command > shell**，只有确实需要管道或重定向时才用 shell。

两者默认都不幂等：每次都执行、每次都报 changed。保证幂等的办法：

- 只读命令：加 `changed_when: false`。
- 一次性操作：用 `creates:`（某文件存在就跳过）或 `removes:`（某文件存在才执行）。
- 需要根据输出判断是否改了东西：`register` 拿到命令结果，再用 `changed_when: <条件>` 判断（第 5 课学 register 后就能写）。

加分点：主动说出 `changed_when: false` 只能用于真正只读的命令，滥用它会让报告失真；以及 `ansible-lint` 的 `no-changed-when` 规则就是专门抓「command/shell 没有 changed_when 也没有 creates/removes」的（第 13 课会用到）。
