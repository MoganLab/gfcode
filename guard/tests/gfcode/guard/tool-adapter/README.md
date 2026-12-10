# (gfcode guard tool-adapter)：工具事件与安全失败

本模块连接 shell 文本、AST 检查、配置加载和 gfcode 的 `tool_call` 事件。它是 PR 2 中唯一知道 bash payload 结构与扩展上下文的位置。

## 1\. sh-guard-check-bash

```scheme
(sh-guard-check-bash command cwd policy) ; => sh-guard-decision?
```

检查顺序：

1. `command` 必须是字符串，否则产生 `input.error` block；
2. policy 有配置错误时产生 `config.error` block；
3. 用 `bash->sh-stem` 解析；`--read-only` 开关生效时优先判定写意图（见 `(gfcode guard readonly)`），命中即返回 `block.read-only`；否则交策略匹配；
4. 解析失败或分析异常统一转成 `analysis.error` block；
5. 返回正常策略决策。

当前实现不区分 `parse.error` 与 `analysis.error`，`sh-guard-decision-parse-error` 也不由适配器写入；PR 2 只保证两者都 fail-closed。

## 2\. sh-guard-check-tool-call

```scheme
(sh-guard-check-tool-call cwd) ; => procedure?
(sh-guard-check-tool-call cwd builtin-path user-path project-path)
(sh-guard-check-tool-call-with-policy cwd policy) ; => procedure?
```

先加载 cwd 对应的策略快照，再返回接收 tool\_call payload 的监听器：

- `bash`：从 `input` 中读取 symbol 或字符串键 `command`，检查并返回 `'continue` 或 `(block reason)`；
- `edit` / `write`：从 `input` 中读取 `path`，合成 `tool` / `write-target` invocation 交给同一套策略匹配；拿不到 `path` 时 fail-closed 返回 block；
- 其他工具：返回 `'continue`；
- 返回 block 后，统一工具执行管线不会调用真实执行器。

三个显式配置路径参数用于测试隔离。监听器持有加载时的 policy，不重复注册扩展事件。

`sh-guard-check-tool-call-with-policy` 不读配置文件，直接使用给定 policy 快照（等价于 `sh-guard-check-tool-call` 的加载步骤被外部接管），供临时叠加层在每次工具调用时换用策略。

## 3\. sh-guard-decision-reason

```scheme
(sh-guard-decision-reason decision) ; => string?
```

取首条 violation 的 reason 作为工具错误原因；没有 violation 时使用通用 Guard block 文本。

## 4\. 安全边界

- Guard 不调用 `select`，不创建审批或授权记忆。
- 解析失败、非法输入、配置错误和分析失败均 block，不能由普通 allow 豁免。
- `edit` / `write` 的路径越界判断以监听器持有的 cwd 为工作区；bash 内部的写命令（如 `>` 重定向、`sed -i`）在 `--read-only` 模式下由 `(gfcode guard readonly)` 拦截，否则不检查。
- cwd 只作为分析上下文传递，不用于执行命令或读取 shell 环境。
- 插件入口仍须保证监听器自身异常不会经 `pi-emit!` 的异常隔离而变成静默放行。
