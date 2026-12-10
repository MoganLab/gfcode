# (gfcode guard readonly)：只读模式开关与 bash 写意图分析

`--read-only` 模式（`gf pi --read-only`）置位进程级开关后，bash 工具里对文件或目录的改动操作一律拦截。edit / write 工具本就受策略管辖，叠加层（或后续策略）负责其只读约束；本模块只管 bash 命令的副作用分析。

## 1\. 进程级开关

```scheme
(sh-guard-read-only!)    ; 置位只读开关
(sh-guard-read-only?)    ; 查询是否生效
```

开关设计仿照 `(liii pi code core extensions discovery)` 的 `--no-guard`：

- 只用进程内 flag + argv，绝不写环境变量（`putenv` 会被子进程继承，agent 启动的 `gf pi` 会跟着变成 read-only）。
- TUI 的 agent 跑在 go 起的独立 s7 会话，主会话的进程内 flag 对 worker 不可见；但 worker 与主会话同进程、共享 argv，故再从 `(command-line)` 兜底识别 `--read-only`，保证 worker 会话同样生效。

## 2\. bash 写意图分析

```scheme
(ast-writes? ast)                  ; => #t / #f
(sh-guard-read-only-decision ast) ; => 'block / 'continue
```

`ast-writes?` 遍历 `bash->sh-stem` 产出的 AST，判断是否含写文件/目录的意图。写意图有三类来源：

| 来源 | 示例 | 判定 |
| --- | --- | --- |
| 写文件的重定向 | `echo x > f`、`echo x >> f`、`echo x 2> f` | `sh-out` / `sh-append` / `sh-err` 指向真实文件即写意图 |
| 恒变命令 | `rm`、`mkdir`、`cp`、`mv`、`chmod`、`tee`、`curl -o` 等 | 不带重定向也直接拦截 |
| 多功能命令的非只读子命令 | `git push`、`npm install` 等 | 只读子命令放行，其余子命令拦 |

特殊处理：

- `2>&1`（`sh-err` 目标为 `'stdout`）把标准错误并入标准输出，不落盘，不算写。
- `<`（`sh-in`）是读输入，不影响只读约束。
- 命令替换内嵌的写命令（如 `echo $(rm x)`）参与分析。
- `env K=V cmd ...` 包装命令跳过赋值词后判定真实命令。
- 多功能命令的未知/动态子命令 fail-closed（拦）。

`sh-guard-read-only-decision` 是面向 tool-adapter 的入口：只在 `sh-guard-read-only?` 为 `#t` 且 `ast-writes?` 为 `#t` 时返回 `'block`，否则 `'continue`。

## 3\. 恒变命令清单

恒变命令即便不配重定向也会改动文件系统，故在只读模式下直接拦截（清单按用途分组、字母序排列）：

| 分组 | 命令 |
| --- | --- |
| 文件系统对象增删改 | `chmod` `chown` `cp` `ln` `mkdir` `mkfifo` `mknod` `mktemp` `mv` `rm` `rmdir` `touch` `truncate` |
| 内容写入/追加/覆盖 | `dd` `install` `tee` |
| 下载落盘 | `curl` `wget` |
| 编辑器/文本改写 | `sed` `vim` `vi` `nano` `ed` |
| 打包/解包 | `tar` `zip` `unzip` `gzip` `gunzip` `bzip2` `xz` |
| 磁盘/分区 | `fdisk` `mkfs` `mount` `umount` |
| 进程/系统副作用 | `kill` `pkill` `shutdown` `reboot` |
| 构建系统（默认产出产物） | `make` `cmake` |

清单追求覆盖面而非绝对完备——重定向检测会补上漏网命令的写操作（`echo x > f` 的写意图由重定向分支捕获）。

## 4\. 多功能命令只读子命令

多功能命令（`git` / `npm` / `pnpm` / `yarn` / `cargo` / `pip` / `go`）不全拦截，按只读子命令清单放行，其余子命令一律拦截：

| 命令 | 只读子命令 |
| --- | --- |
| `git` | `status` `log` `show` `diff` `blame` `ls-files` `ls-tree` `branch` `remote` `rev-parse` `cat-file` `config` `grep` `shortlog` `reflog` `describe` `name-rev` `whatchanged` |
| `npm` | `ls` `list` `outdated` `view` `info` `explain` `why` `version` `root` `config` `ping` `repo` |
| `pnpm` | `ls` `list` `outdated` `why` `view` `info` `config` `root` `version` |
| `yarn` | `info` `list` `outdated` `why` `version` `config` |
| `cargo` | `tree` `metadata` `search` `locate-project` `vendor` `init` |
| `pip` | `list` `show` `search` `index` `hash` `debug` `cache` |
| `go` | `doc` `version` `env` `list` `vet` `fmt` `help` |

## 5\. 与既有 guard 的职责划分

只读模式只拦截 bash 命令的写意图，结构非法（解析/分析异常）仍交由既有 guard 的 `analysis-error` block 兜底；edit / write 工具的只读约束由策略（叠加层或后续规则）负责。只读模式优先于策略匹配：命中写意图即拦截，不再进入策略匹配。
