# (liii pi code session-state) 模块函数分类索引

`(liii pi code session-state)` 提供恢复会话时投影状态的读取与合并能力。

使用时导入：

```scheme
(import (liii pi code session-state))
```

## 查看函数文档

```bash
gf doc pi-load-session-state
gf doc pi-resolve-session-state
gf doc pi-session-state-of
```

## 函数分类索引

### 投影状态
- `pi-load-session-state` - 从启动时恢复的会话文件读取投影状态
- `pi-resolve-session-state` - 将恢复的投影状态合并进 Agent 配置（all-in-one 伪模型会话不被 assistant 来源的物理节点覆盖）
- `pi-session-state-of` - 按会话文件路径读取投影状态


## 补充说明（源码注释迁移）

- 恢复会话时的投影状态合并（1201-12）：优先级为"CLI 显式参数 > 投影状态 > cfg"，state 结构对齐 1201-09（`... (thinkingLevel . 字符串|#f) (model . ((provider . str) (modelId . str)))|#f ...`）。返回 `(values 合并后的 cfg 警告列表)`，警告只用于 stderr 提示不影响退出码。字段访问兼容字符串键与符号键，非 alist 时返回 `#f`。
- 级别全集与 interactive 层一致（flow 不能反向依赖 interactive）。应用状态里的模型：重新解析凭证与元数据；无凭证、模型不在目录或元数据缺失时保留 cfg 的模型并返回警告。
- source 为模型来源类型：model_change（用户显式切换）或 assistant（assistant 消息里记录的实际服务节点），`#f` 表示来源未知。intent 为用户模型意图（会话中最后一条 model_change 的模型，`#f` 表示从未切换过）。
- 元供应商伪模型会话：assistant 消息里记的是上一轮实际服务的物理节点不是用户选择的模型。若用它覆盖伪模型请求就会绕开 all-in-one 链式调度，节点 429 重试耗尽后不再切换备用节点。仅当用户从没切过模型（intent 为 `#f`）或最后一次显式切换的目标仍是伪模型时才保留伪模型；用户显式切到其他物理模型时照常应用。协议标识与认证头随 provider/model 变化而更新：同一 provider 下也可能存在不同协议（如 google 下的 Vertex OpenAI 兼容模型），不能只按 provider 重置否则会把 openai-completions 覆盖回 Gemini。provider 级代理随 provider 变化而重算。
- 应用状态里的思考等级：非法值收敛为 off；合法但模型不支持时按模型可用级别收敛（对齐上游 `clampThinkingLevel`：先向高、再向低）。用户主动设置过的等级保留显式覆盖语义，自动收敛产生的值不算新的用户意图。写入等级并标记为显式覆盖（来自用户主动设置的会话状态）。
- 合并投影状态：CLI 显式 `--provider`/`--model` 时完全不应用状态模型（避免混搭），显式 `--thinking` 时不应用状态思考等级；state 为 `#f` 或字段缺失时 cfg 原样返回。1201-09 用 modelId 兼容 TUI 状态条目写入的 model-id；模型来源类型 model_change（用户显式切换）/ assistant（实际服务节点）；用户模型意图会话中最后一条 model_change 的模型（`#f` 表示从未切换过）。
- 从启动时恢复的会话文件读取投影状态：只处理 `--continue`/`--session-file`/`--resume` 命中的会话；`--no-session` 或无恢复来源时返回 `#f`。按会话文件路径读取投影状态（`/resume` 切换到目标会话后回传其模型与思考等级），状态缺失、文件不存在或读取失败时返回 `#f` 不影响会话切换本身。
