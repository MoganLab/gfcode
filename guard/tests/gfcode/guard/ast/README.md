# (gfcode guard ast)：AST 检查组合层

本模块把 walker 和 policy 组合为宿主无关的 AST 检查 API。它不负责 shell 文本解析、JSON 文件加载或扩展事件转换。

## sh-guard-check-ast

```scheme
(sh-guard-check-ast ast cwd policy) ; => sh-guard-decision?
```

参数：

- `ast`：`bash->sh-stem` 产生的 sh-stem；
- `cwd`：分析上下文工作目录，用于解析重定向写目标与 `cd` 跟踪（见 `../walker/README.md`）；
- `policy`：已加载的 `sh-guard-policy`。

处理过程：

```text
ast -> sh-guard-has-glob? --(含 sh-glob)--> block.globbing
     -> sh-guard-walk -> invocation 列表
     -> sh-guard-decide-invocations -> sh-guard-decision
```

返回值由 `(gfcode guard types)` 定义。调用方可以用 `sh-guard-decision-effect` 判断 allow/block，用 `sh-guard-decision-violations` 获取全部命中项。

含 `sh-glob` 活动模式节点（未引用的 `*` `?` `[...]`）时直接返回 block，
rule-id 为 `block.globbing`，reason 提示 gfsh 不支持 pathname expansion，
避免把活动模式当作字面路径审批。

该函数不执行 AST、不展开变量、不读取配置。非法 AST 产生的分析异常由宿主适配层捕获并 fail-closed。
