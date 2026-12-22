# (gfcode guard command find)：find 参数解析与写权限

本模块把 `find` 的参数静态解析为链接模式、搜索起点、删除/文件输出动作与内嵌执行动作，并据此产生写权限请求。模块只做参数结构分析：不执行 `find`、不遍历目录、不判断实际匹配文件，也不枚举删除清单。

## 1\. parse-find

```scheme
(parse-find argv) ; => 关联列表
```

`argv` 为已静态展开的参数列表（静态参数为字符串，动态参数以 `#f` 占位）。

返回关联列表：

| 键          | 类型               | 含义                                                                                                                                |
| ----------- | ------------------ | ----------------------------------------------------------------------------------------------------------------------------------- |
| `link-mode` | `'P` / `'H` / `'L` | 符号链接模式，默认 `'P`；`-follow` 归为 `'L`。                                                                                      |
| `starts`    | 列表               | 搜索起点（自然顺序），未给出时为 `(".")`；动态起点保留为 `#f`。                                                                     |
| `delete?`   | 布尔               | 是否包含 `-delete` 动作。                                                                                                           |
| `outputs`   | 列表               | `-fprint` / `-fprint0` / `-fls` / `-fprintf` 的输出文件参数（自然顺序），缺参或动态为 `#f`。                                        |
| `execs`     | 列表               | 每个元素为 `(action-kind command-argv terminator)`，记录 `-exec` / `-execdir` / `-ok` / `-okdir` 的命令参数及终止符（`;` 或 `+`）。 |

### 搜索起点与表达式切分

- 前置选项 `-H` / `-L` / `-P`、`-O...` 在搜索起点之前识别；`--` 之后允许以 `-` 开头的起点路径。
- 遇到 `(`、`!` 或选项形主项后进入表达式部分，不再把后续非选项词当作搜索起点。
- 表达式内按已知测试项的参数个数跳过操作数（如 `-name`、`-type`、`-newerXY` 等），因此 `find . -name -delete` 中第二个 `-delete` 只是匹配模式，不会误触发删除权限。
- 表达式位置出现非字符串（动态词 `#f`）时抛 `sh-guard-analysis-error`（fail-closed），因为无法排除它本身是 `-delete` 等写动作。

### 执行动作识别

- `-exec` / `-execdir` / `-ok` / `-okdir` 收集到独立 `;` 或末尾 `+` 终止符；`+` 必须是仅含单个尾随 `{}` 的合法形式（末尾参数恰为 `"{}"`，前面参数不再包含 `"{}"`）。
- 空命令、缺失终止符、非法 `+` 形式均抛 `sh-guard-analysis-error`。

## 2\. find-permissions

```scheme
(find-permissions parsed) ; => 权限请求列表
```

- 只读查询（`-print` / `-printf` / `-ls` / 测试表达式）返回 `'()`，不产生写目标。
- `-delete`：在默认 `-P` 模式下，每个搜索起点产生一条 `entry?=#t` 的写权限（以搜索起点代表潜在递归删除范围，不跟随最终符号链接，不读取目录内容）。非 `-P`（`-H` / `-L` / `-follow`）模式下链接可能指向工作区外，产生 `unknown-write-target`。
- 文件输出：`-fprint` / `-fprint0` / `-fls` / `-fprintf` 的文件参数产生 `entry?=#f` 的写权限；`/dev/stdout`、`/dev/stderr`、`/dev/null` 不产生文件写权限。动态或缺失文件参数标记 `unknown-write-target`。

## 3\. find-exec-commands

```scheme
(find-exec-commands parsed placeholder) ; => 命令描述列表
```

`placeholder` 为 walker 解析出的单一静态 `-P` 模式搜索起点绝对路径；多起点、动态起点或非 `-P` 链接模式时 walker 传入 `#f`，`{}` 随之保守标记为无法定址。

返回列表每项为：

```scheme
((command . cmd) (args . args) (dir-action? . bool))
```

- `{}` 替换：参数恰为 `"{}"` 时替换为 `resolve-start` 的返回值；嵌在其他字符串中的 `{}` 保守替换为 `#f`（无法静态定址）。
- 非 `-P` 链接模式下匹配项可能来自链接指向的外部位置，即使起点在本地，`{}` 也统一替换为 `#f`（下游权限解析为 `unknown-write-target`）。
- `-execdir` 与 `-okdir` 的 `dir-action?` 为 `#t`。walker 将这类内嵌命令放在 `cwd` 未知的上下文中解析权限，使相对路径写目标标记为 `unknown-write-target`（因为运行目录是各匹配项所在目录），绝对写目标仍按原路径裁决。
- 动态命令名（`#f`）以及 shell 二次解释（`sh` / `bash` / `zsh` / `dash` / `ksh` / `cmd` / `powershell` / `pwsh` 及其常见可执行文件形式）抛 `sh-guard-analysis-error`，由 tool-adapter 转为 `analysis.error` block。`find` 自身的 Shell 重定向仍由 walker 统一处理。

## 4\. 与默认策略的关系

- `find . -name '*.scm'`、普通读取等无写目标命令不受 `block.bash.outside-workspace` 影响，只读越界搜索也放行。
- 工作区内 `-delete`、`-fprint` 放行；越界目标命中 `block.bash.outside-workspace`，系统临时目录目标可由 `allow.bash.tmpdir` 放行。
- `find . -exec rm {} +` 在单一静态起点位于工作区内时放行；`find ../outside -exec rm {} +`、多起点 `{}` 写操作及动态起点 `{}` 写操作均被拦截或 fail-closed。
