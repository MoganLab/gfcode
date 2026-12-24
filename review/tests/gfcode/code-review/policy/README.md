# (gfcode code-review policy) 模块函数分类索引

`(gfcode code-review policy)` 负责审查会话的只读约束：在会话窗口内开启 guard 临时叠加层，在默认三层 policy 之上追加“工作区内禁止 edit / write”两条内置规则（`block.edit.inside-workspace` / `block.write.inside-workspace`），窗口结束后自动恢复。

使用时导入：

```scheme
(import (gfcode code-review policy))
```

## 查看函数文档

```bash
gf doc pi-review-with-guard-policy
```

## 函数分类索引

### 只读叠加层

- `pi-review-with-guard-policy` - 在 thunk 执行期间叠加只读规则；正常返回或抛异常都恢复原叠加层

## 与 guard 的关系

叠加层由 `(gfcode guard overlay)` 提供，规则来自 guard 内置规则库 `guard/resources/rules/`，不落盘任何文件，也不改写三层配置。

- CLI 入口 `run-code-review-flow` 把整个会话（含 fallback 重试）包在窗口内；
- 交互 `/review` 的 `%run-isolated` 窗口同时开启叠加层，主会话与降级重试都受同一约束。

审查不再自己包装 `execute-tool-call`，也不再裁剪工具列表；工作区内的 `edit` / `write` 由 policy 拦截，工作区外（如临时副本）仍可写。bash 不受路径策略约束，仍由审查提示词约束。


## 补充说明（源码注释迁移）

- 在 thunk 执行期间叠加只读规则；正常返回或抛异常都会恢复原叠加层。
