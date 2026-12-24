# (gfcode guard tool-adapter)：工具事件与安全失败

本模块连接 shell 文本、AST 检查、配置加载和 gfcode 的 `tool_call` 事件。它是 PR 2 中唯一知道 bash payload 结构与扩展上下文的位置。

## 1\. sh-guard-check-bash

```scheme
(sh-guard-check-bash command cwd policy) ; => sh-guard-decision?
```

检查顺序：

1. `command` 必须是字符串，否则产生 `input.error` block；
2. policy 有配置错误时产生 `config.error` block；
3. 用 `bash->sh-stem` 解析并调用 `sh-guard-check-ast`，解析失败或分析异常统一转成 `analysis.error` block；
4. 返回正常策略决策。

当前实现不区分 `parse.error` 与 `analysis.error`，`sh-guard-decision-parse-error` 也不由适配器写入；PR 2 只保证两者都 fail-closed。

## 2\. sh-guard-check-tool-call

```scheme
(sh-guard-check-tool-call cwd) ; => procedure?
(sh-guard-check-tool-call cwd builtin-path user-path project-path)
(sh-guard-check-tool-call-with-policy cwd policy) ; => procedure?
```

先加载 cwd 对应的策略快照，再返回接收 tool\_call payload 的监听器：

- `bash`：从 `input` 中读取 symbol 或字符串键 `command`，解析 sh-stem 并提取重定向写目标（`>` / `>>` / `2>`），交给同一套路径策略匹配；检查并返回 `'continue` 或 `(block reason)`；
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
- `edit` / `write` 的路径越界判断以监听器持有的 cwd 为工作区；bash 重定向（`>` / `>>` / `2>`）写目标同样按 cwd 解析并受路径规则约束；已接入命令自身的文件写入语义（`sed -i` 就地修改、`cp` 复制目的地、`mv` 源路径与目的地、`rm` 删除目标、`git` 分支切换写目标、`find` 删除/文件输出/内嵌执行命令写目标、`touch` 时间戳修改/创建写目标）也提取写目标参与同一套路径裁决；`find -exec` 中的 `sh -c` 等不可安全静态解释的形式抛分析异常并转为 `analysis.error` block（见 walker README）。
- cwd 只作为分析上下文传递，不用于执行命令或读取 shell 环境。
- 插件入口仍须保证监听器自身异常不会经 `pi-emit!` 的异常隔离而变成静默放行。


## 补充说明（源码注释迁移）

- edit / write 工具：把 path 合成 invocation 交给同一套策略匹配，写目标恒为入参 path。
- 路径形态预检：Windows 上 MSYS/POSIX 风格路径（`/c/...` `/tmp/...`）会被底层 `path-resolve` 当相对路径误解析，落点既不命中真实文件也不在工作区内，笼统报"禁止向工作区之外的文件写入"反而掩盖了真正成因。复用 gfsh 的检测与文案，在策略匹配之前拦截，向 agent 返回可读的 Windows 风格建议。非 Windows / 非 MSYS 路径放行。read / edit / write 三个带 path 的文件工具统一在此守卫，避免各工具各自重复实现。guard 返回给 agent 的文案不带 gfsh 前缀（与 gfsh 内建/重定向的文案区分），故本地裁掉统一文案的 `"gfsh: "` 前缀，仅保留 `"<tool>: MSYS-style ..."` 形态。
- `sh-msys-error-message` 固定以 `"gfsh: "` 开头，guard 调用点裁掉它。
- 命中需拦截的 MSYS 路径则返回 block 决策，否则 `#f`。`/tmp` 与单字母盘符路径已由权限层规范化为真实绝对路径，不再拦截；其余 MSYS 虚拟挂载点（`/usr` 等）无通用 Windows 映射，仍按原语义提示。path 缺失或非字符串一律不命中，把"无 path"的 fail-closed 留给 `sh-guard-check-file-tool`。
- 拿不到 path 就无法判断是否越出工作区，按 fail-closed 处理。
- MSYS 路径形态预检先于策略匹配，统一覆盖 read/edit/write，避免笼统的 outside-workspace 报错掩盖真正成因。非 MSYS 路径按 tool 分流：edit/write 交策略匹配，read 未受管放行。
- 显式 policy 版本：供临时叠加层在每次工具调用时换用策略快照。可选 `extra-workspaces`：额外工作区目录（add-dir）绝对路径列表，在判定期间绑定到 guard 动态参数，使 outside-workspace 规则把这些目录也视为"工作区内"。
