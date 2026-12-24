# (gfcode guard walk-ctx)：写目标静态分析上下文

本模块为 `(gfcode guard walker)` 提供无副作用的静态分析上下文：跟踪 cwd 与变量赋值、展开词节点、规范路径并解析重定向写目标。它不执行命令、不切换真实目录、不读取会话变量表之外的状态（仅 `getenv` 读环境）。

`unknown-write-target` 与 `#f` 的区别：`#f` 表示“无写操作”（普通命令、`/dev/null`、`2>&1`、输入重定向），`'unknown-write-target` 表示“存在写操作但无法静态确定落点”。policy 据此 fail-closed：unknown 命中 block 规则则 block，且不会被 allow 规则放行。

## 导出函数

| 函数 | 说明 |
| --- | --- |
| `unknown-write-target` | 写目标无法静态确定时的标记值。 |
| `make-ctx` / `ctx-cwd` / `ctx-cwd-known?` | 构造上下文、读取当前目录与已知性。 |
| `ctx-set-cwd!` / `ctx-set-cwd-unknown!` / `ctx-put-var!` | 更新 cwd、标记 cwd 未知、写入变量。 |
| `ctx-snapshot` / `ctx-restore!` | 保存与恢复上下文快照（子 shell/管道/循环边界隔离用）。 |
| `expand-word-to-string` | 把词节点静态展开为字符串，不可定返回 `#f`。 |
| `resolve-path-string` / `resolve-path-word` | 路径规范化为绝对路径；cwd 未知或展开失败返回 `unknown-write-target`。 |
| `null-device?` / `redirect-target-stdout?` / `redirect-write-target` | 空设备识别、`2>&1` 识别、重定向目标转写目标。 |
| `home-dir` / `tilde-command-name` | 平台 home 目录、命令头波浪号展开。 |
| `assignment-word?` / `env-command-args` | `VAR=val` 识别、`env` 选项/赋值过滤。 |
| `apply-cd!` | 跟踪 `cd` 对 cwd 的影响。 |

本模块只由 `(gfcode guard walker)` 导入，不作为额外扩展入口。


## 补充说明（源码注释迁移）

- 写目标无法静态确定的标记 `'unknown-write-target`：与 `#f`（无写操作）区分，policy 据此 fail-closed。
- 将所有已跟踪变量标记为未知（`#f`，优先于 getenv 回退），用于循环发散无法收敛时的 fail-closed。
- 比较两个快照是否等价：cwd 的已知性与取值一致，且变量绑定集合一致（顺序无关，同名变量取值相同）。用于循环体定点收敛判定。
- 保守合并多个分支可能的终态快照（`sh-and`/`sh-or` 等条件执行）：cwd 在各分支不一致或任一不可定 -> 未知；变量在各分支取值不一致 -> 存为 `#f`（未知，优先于 getenv 回退的 fail-closed）。仅当所有分支一致时才保留确定值。空快照列表不修改 ctx。
- 把词节点展开为字符串：静态可定则返回字符串，否则 `#f`。不执行命令替换、不读取会话变量表之外的状态（仅 getenv 读环境）。
- 规范化为绝对路径：绝对路径直接 resolve；相对路径按当前 cwd 拼接。cwd 不可定或展开失败时返回 `unknown-write-target`。Windows 下 POSIX/MSYS 风格路径（`/tmp`、`/c/...`）先经 `normalize-windows-permission-path` 解析为真实绝对路径，再进入通用 resolve；仅用于权限判断，不改写原始 AST。
- 目录项变更（如 mv 源）：解析父目录但保留最终项名，不跟随最终符号链接。绝对路径取父目录 resolve 后拼接 basename；相对路径按 cwd 拼后再同样处理。Windows 下 POSIX/MSYS 路径先规范化为真实绝对路径（仅用于权限判断）。
- 重定向目标 -> 写目标（绝对路径 / `unknown-write-target`）或 `#f`（非写操作）。
- 命令头波浪号展开（`~/bin/tool`、`~`）：`~` 只展开为当前用户 home 目录，不执行命令、不依赖会话变量。取词面路径（`~` 原样保留）作为命令名，策略按 basename 匹配仍精确生效。其余动态头（`$VAR`、`$(...)`）无法静态得知命令身份，由 walker 拒绝分析。
- env 终止性选项：env 打印版本/帮助后直接退出，不执行子命令，因此对 guard 无副作用，返回空调用列表即可。只认 `--version`/`--help` 这两种跨实现（GNU/uutils）通用的长形式，短形式 `-V`/`-h` 跨实现不一致。
- cd 跟踪当前目录：仅静态可定时更新 ctx；不可定则标记 cwd 未知，后续相对写目标据此 fail-closed。选项形参数（`-` / `-P` 等）一律保守未知。
