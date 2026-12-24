# (gfcode guard command mv)：mv 参数解析与写权限

本模块把 `mv` 的参数静态解析为源文件与目的地，并据此产生写权限请求。与 `cp` 不同，`mv` 会移除原路径，因此**源路径与目的地都属于写操作**，各自产生一条写权限。本模块不递归扫描目录、不判断目录是否存在、不解析符号链接语义。

## 1. parse-mv

```scheme
(parse-mv argv) ; => 关联列表
```

`argv` 为已静态展开的参数列表：静态参数为字符串，动态参数以 `#f` 占位。

返回带标签的关联列表：

| 键                | 类型      | 含义                                                              |
| ----------------- | --------- | ----------------------------------------------------------------- |
| `target-directory` | 字符串/#f | `-t DIR` / `--target-directory=DIR` / `--target-directory DIR` 指定目录。 |
| `target-given?`   | 布尔      | 是否显式给定 `-t` / `--target-directory`（目录可能动态）。         |
| `no-target?`      | 布尔      | `-T` / `--no-target-directory` 标记末参数非目录。                 |
| `sources`         | 列表      | 源文件（自然顺序），静态为字符串，动态为 `#f`。                    |

### 选项识别

- `-t DIR`、`-tDIR`、`--target-directory=DIR`、`--target-directory DIR`：设定目标目录。
- `-T`、`--no-target-directory`：标记末参数是普通文件目的地（无 `-t` 时）。
- 合并短选项集群中的 `T`（如 `-fT`、`-nT`）也设 `no-target?`。
- 其余以 `-` 开头的词当作不关心的通用选项跳过（`-f`/`-i`/`-n`/`-v` 等）。
- `--` 之后全为操作数（源文件）。

`target-given?` 区分"未指定 `-t`"与"`-t` 给定但目录动态（`#f`）"：前者按多源末参数规则判定目的地，后者目录标记为 `unknown-write-target` 且源仍计入。

## 2. mv-permissions

```scheme
(mv-permissions parsed) ; => 权限请求列表
```

- `-t`/`--target-directory` 指定目录（静态）时：写目标为该目录，源仍按原路径计。
- `-t`/`--target-directory` 给定但目录动态（`#f`）时：目录标记 `unknown-write-target`，源照旧计入。
- 无 `-t` 时：多源末参数是目的地，其余为源；单源无目的地时目的地标记 `unknown-write-target`，源仍计入。
- 任意路径动态（`#f`）时该路径标记 `unknown-write-target`，交由 policy fail-closed。
- 无参数时标记 `unknown-write-target`。

权限请求为 `sh-guard-permission` 记录（`kind` 固定 `'write`，`path` 为字符串或 `'unknown-write-target`），由 walker 统一转换为写目标后参与路径规则裁决。每个源路径与目的地各成独立 invocation，任一越界即整体 block。

## 3. 与默认策略的关系

`mv` 接入 walker 后，源路径与目的地分别作为写目标参与 `block.bash.outside-workspace`（priority 20，`pathPrefixNegate`）与 `allow.bash.tmpdir`（priority 30，`@tmpdir`）的路径裁决：

- 工作区内重命名（源与目的地均在工作区内）放行。
- 源或目的地任一越出工作区即拦截，临时目录内的目标可由 `allow.bash.tmpdir` 放行。
- 动态源或动态目的地 fail-closed 拦截。


## 补充说明（源码注释迁移）

- mv 会移除原路径，源与目的地都属于写操作：各自产生一条写权限。`-t`/`--target-directory` 指定目录时（含目录动态）：写目标为该目录，源仍按原路径计。无 `-t` 时：多源末参数为目的地，其余为源；单源无目的地则目的地不可定，源仍计入。任意动态路径标记 `unknown-write-target`，交由 policy fail-closed。
