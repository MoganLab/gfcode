# (gfcode guard command cp)：cp 参数解析与写权限

本模块把 `cp` 的参数静态解析为源文件与目的地，并据此产生写权限请求。它只限制复制**目的地**，不限制源文件的读取；不递归扫描目录、不判断目录是否存在。

## 1\. parse-cp

```scheme
(parse-cp argv) ; => 关联列表
```

`argv` 为已静态展开的参数列表：静态参数为字符串，动态参数以 `#f` 占位。

返回带标签的关联列表：

| 键                 | 类型      | 含义                                              |
| ------------------ | --------- | ------------------------------------------------- |
| `target-directory` | 字符串/#f | `-t DIR` / `--target-directory=DIR` 指定目录。    |
| `no-target?`       | 布尔      | `-T` / `--no-target-directory` 标记末参数非目录。 |
| `sources`          | 列表      | 源文件（自然顺序），静态为字符串，动态为 `#f`。   |

### 选项识别

- `-t DIR`、`--target-directory=DIR`：设定目标目录。
- `-T`、`--no-target-directory`：标记末参数是普通文件目的地（无 `-t` 时）。
- 其余以 `-` 开头的词当作不关心的通用选项跳过（`-r`/`-R`/`-a`/`-v`/`-f` 等）。
- `--` 之后全为操作数（源文件）。

## 2\. cp-permissions

```scheme
(cp-permissions parsed) ; => 权限请求列表
```

- `-t`/`--target-directory` 指定目录时：写目标为该目录。
- 否则多源复制时末参数是目的地。
- `-T` 时末参数作普通文件目的地。
- 目的地为动态（`#f`）时权限记录的 `path` 为 `'unknown-write-target`，交由 policy fail-closed。
- 仅一个源且无 `-t`、无 `-T` 时（缺目的地）`path` 为 `'unknown-write-target`。

权限请求为 `sh-guard-permission` 记录（`kind` 固定 `'write`，`path` 为字符串或 `'unknown-write-target`），由 walker 统一转换为写目标后参与路径规则裁决。
