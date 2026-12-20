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
