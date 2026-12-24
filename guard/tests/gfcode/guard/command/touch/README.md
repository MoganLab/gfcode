# (gfcode guard command touch)：touch 参数解析与写权限

本模块把 `touch` 的参数静态解析为文件操作数与符号链接模式，并据此产生写权限请求。`touch` 对每个操作数修改访问/修改时间戳，不存在时创建空文件（除非 `-c` / `-h` 抑制创建），因此每个操作数都是写目标。本模块不执行 `touch`、不判断文件是否存在、不读取或校验参考文件。

## 1. parse-touch

```scheme
(parse-touch argv) ; => 关联列表
```

`argv` 为已静态展开的参数列表：静态参数为字符串，动态参数以 `#f` 占位。

返回带标签的关联列表：

| 键                | 类型   | 含义                                                                 |
| ----------------- | ------ | -------------------------------------------------------------------- |
| `operands`        | 列表   | 文件操作数（自然顺序），静态为字符串，动态为 `#f`。                  |
| `no-dereference?` | 布尔   | `-h` / `--no-dereference` 是否生效。                                 |
| `help?`           | 布尔   | `--help` / `--version` 标记，不产生文件写权限。                      |

### 选项识别

- 无参数短选项 `-a` / `-c` / `-f` / `-h` / `-m` 及对应长选项（`--no-create` / `--no-dereference` / `--time=atime` 等）。
- 取值短选项 `-d` / `-r` / `-t`：支持分离取值（`-d yesterday`）、粘连取值（`-dyesterday`）；对应长选项 `--date` / `--reference` / `--time` 支持 `=` 与分离两种形式。
- 取值选项的值被丢弃：它既不是写目标，也不限制读取来源（`-r` 参考文件只是读取时间戳，不在此产生写权限，也不限制其位置）。动态值以 `#f` 占位时只跳过该值。
- 支持短选项集群，如 `-am`、`-ch`；集群中的取值选项消费集群剩余部分或下一个参数。
- `--` 之后全为操作数（含以 `-` 开头的文件名）。
- 单独 `-` 表示与标准输出关联的文件，计入操作数，由 touch-permissions 标为 `'unknown-write-target`（其路径静态不可定，fail-closed）。
- `--help` / `--version` 标记 `help?`，不产生文件操作数。
- 无法识别的短选项抛 `sh-guard-analysis-error`（fail-closed），避免把选项值误当成文件。

### 动态参数语义

- `touch $FILE`：操作数动态，写目标不可定，权限记录的 `path` 为 `'unknown-write-target`，由 policy fail-closed。
- `touch -d $DATE a.txt`：日期值动态只被跳过，静态操作数照旧计入。

## 2. touch-permissions

```scheme
(touch-permissions parsed) ; => 权限请求列表
```

- 每个操作数产生一条写权限。默认形式 `entry?` 为 `#f`（跟随最终符号链接，按写穿透路径解析）；`-h` / `--no-dereference` 时 `entry?` 为 `#t`（按目录项词法路径裁决，不跟随最终符号链接）。
- 任意动态路径（`#f`）标记为 `'unknown-write-target`，交由 policy fail-closed。
- 单独 `-` 表示与标准输出关联的文件，路径静态不可定，标记为 `'unknown-write-target`。
- 无操作数时标记为 `'unknown-write-target`。
- `--help` / `--version`（`help?` 为真）返回 `'()`，不产生写权限。

权限请求为 `sh-guard-permission` 记录（`kind` 固定 `'write`，`path` 为字符串或 `'unknown-write-target`），由 walker 统一转换为写目标后参与路径规则裁决。每个操作数各成独立 invocation，任一越界即整体 block。

## 3. 与默认策略的关系

`touch` 接入 walker 后，文件操作数作为写目标参与 `block.bash.outside-workspace`（priority 20，`pathPrefixNegate`）与 `allow.bash.tmpdir`（priority 30，`@tmpdir`）的路径裁决：

- 工作区内 touch（目标在工作区内）放行。
- 任一操作数越出工作区即拦截，临时目录内的目标可由 `allow.bash.tmpdir` 放行。
- 动态操作数 fail-closed 拦截。
- `-h` 形式按目录项裁决：工作区内符号链接即使指向工作区外，touch 链接本身也放行；默认形式跟随最终符号链接，链接指向工作区外时拦截。
- `find -exec touch {} +` 经 walker 的内嵌命令分派复用本模块：单一静态 `-P` 模式起点位于工作区内时放行。

touch 命令自身的重定向写目标（如 `touch a > ../out.txt`）仍由 walker 统一提取，与 touch 写目标各成独立 invocation，任一越界即整体 block。


## 补充说明（源码注释迁移）

- 取值选项的值被丢弃：它既不是写目标，也不限制读取来源（`-r` 参考文件只是读取时间戳）。动态值以 `#f` 占位时只跳过该值，不产生写权限。
- touch 对每个操作数修改时间戳，不存在时创建空文件（除非 `-c` / `-h` 抑制创建）。无论是否新建，操作数本身都是写目标。默认形式跟随最终符号链接（`entry?=#f`：按写穿透路径解析，物理解析链接指向）；`-h` 只改链接本身（`entry?=#t`：按目录项词法路径裁决，不跟随最终符号链接）。`-r` 参考文件只是读取来源，不在此产生写权限，也不限制其位置。操作数 `"-"` 指与标准输出关联的文件，其路径静态不可定，按 `unknown-write-target` fail-closed。
