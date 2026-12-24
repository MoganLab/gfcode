# (gfcode guard overlay)：临时叠加层

`(gfcode guard overlay)` 让宿主在既有三层 policy 之上临时叠加内置规则库里的若干 rule-id，作用域结束后自动恢复。典型用途是 code-review 的只读审查会话：在默认 policy 上追加“工作区内禁止 edit / write”。

叠加层只追加/覆盖规则（按 rule-id），不改写三层配置文件，也不落盘任何文件。

## 1\. 状态与作用域

```scheme
(sh-guard-overlay-rule-ids)        ; => 当前生效的 rule-id 列表（内层优先、去重）
(sh-guard-push-rule-ids! rule-ids) ; 压入一层
(sh-guard-pop-rule-ids!)           ; 弹出一层；空栈时保持为空
(sh-guard-with-rule-ids rule-ids thunk) ; dynamic-wind 作用域，异常也恢复
```

叠加栈是进程级状态：内层（后 push）优先，重复 id 只保留最内层的一次。`sh-guard-with-rule-ids` 返回 `thunk` 的返回值，`thunk` 抛异常时异常继续上抛、叠加层仍然恢复。

## 2\. sh-guard-overlay-policy

```scheme
(sh-guard-overlay-policy base) ; => sh-guard-policy?
```

把当前叠加层合并进 `base`（通常是 `sh-guard-load-policy` 的三层合并结果）：

- 没有叠加层、或 `base` 已带配置错误时原样返回 `base`；
- 否则按 rule-id 合并叠加规则：同 id 规则覆盖 `base`，不同 id 追加；
- 叠加规则加载失败（rule-id 不存在、文件无法解析或字段非法）时返回带 `config-error` 的 policy，后续决策一律 block（fail-closed）。

## 3\. 与监听器的关系

`sh-guard-check-tool-call-with-policy` 接受显式 policy 快照；扩展入口 `(gfcode guard index)` 在每次 `tool_call` 时读取当前叠加层：没有叠加层就用按 cwd 缓存的基础监听器，有叠加层就按 `(cwd . rule-ids)` 缓存叠加监听器。

## 4\. 安全边界

- 叠加层只影响开启窗口内的工具调用；窗口结束后恢复原 policy。
- 叠加规则同样来自内置规则库，路径判定沿用 policy 模块的物理落点与 fail-closed 语义。
- 叠加层是进程级状态，不跨进程；宿主必须用 `sh-guard-with-rule-ids` 或成对的 push/pop 保证恢复。


## 补充说明（源码注释迁移）

- 栈：最近一次 push 在表头，作用域嵌套时内层优先。
- 当前生效的 rule-id 列表：内层优先，重复 id 只保留最内层的一次。
- `sh-guard-with-rule-ids` 为作用域式开启：thunk 正常返回或抛异常都保证弹出。
- 合并进 base policy：同 id 规则覆盖 base；base 已有配置错误时原样返回；叠加规则加载失败按 fail-closed 处理。
