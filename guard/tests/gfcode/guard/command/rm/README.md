# (gfcode guard command rm)：rm 参数解析与删除目标写权限

本模块把 `rm` 的参数静态解析为删除目标操作数，并据此产生写权限请求。`rm` 移除操作数对应的目录项，因此每个操作数都属于写操作。本模块不递归扫描目录、不判断目录或文件是否存在、不解析符号链接语义。

## 1\. parse-rm

```scheme
(parse-rm argv) ; => 关联列表
```

`argv` 为已静态展开的参数列表：静态参数为字符串，动态参数以 `#f` 占位。

返回带标签的关联列表：

| 键         | 类型 | 含义                                              |
| ---------- | ---- | ------------------------------------------------- |
| `operands` | 列表 | 删除目标（自然顺序），静态为字符串，动态为 `#f`。 |

### 选项识别

- 其余以 `-` 开头的词当作不关心的通用选项跳过（`-r`/`-f`/`-i`/`-v`/`--recursive`/`--force` 等）。
- `--` 之后全为操作数（删除目标）。
- 非字符串（动态词 `#f`）也算操作数（删除目标不可定）。

## 2\. rm-permissions

```scheme
(rm-permissions parsed) ; => 权限请求列表
```

- 每个操作数产生一条写权限，`entry?` 固定为 `#t`（目录项变更）：解析父目录但保留最终项名，不跟随最终符号链接，与 `mv` 源路径一致。
- 任意动态路径（`#f`）标记为 `unknown-write-target`，交由 policy fail-closed。
- 无操作数时标记为 `unknown-write-target`。

权限请求为 `sh-guard-permission` 记录（`kind` 固定 `'write`，`path` 为字符串或 `'unknown-write-target`），由 walker 统一转换为写目标后参与路径规则裁决。每个操作数各成独立 invocation，任一越界即整体 block。

## 3\. 与默认策略的关系

`rm` 接入 walker 后，删除目标作为写目标参与 `block.bash.outside-workspace`（priority 20，`pathPrefixNegate`）与 `allow.bash.tmpdir`（priority 30，`@tmpdir`）的路径裁决：

- 工作区内删除（目标在工作区内）放行。
- 任一删除目标越出工作区即拦截，临时目录内的目标可由 `allow.bash.tmpdir` 放行。
- 动态删除目标 fail-closed 拦截。
- 删除工作区内指向工作区外的符号链接本身：按目录项（词法路径）裁决，不跟随 referent，放行。
