# (liii highlight definition-rules)

从 syntax JSON 解析规则与关键字列表，导出均以 `%` 前缀属 highlight 域内部使用。

- `%parse-kw-lists` - 解析关键字列表
- `%parse-context-rules` - 解析单个上下文的规则集合

## 设计说明

- 解析规则上的结构事件：字符串简写，或 `{"type": ..., "structure": ...}`。
  返回事件名称字符串；未声明时返回 `#f`。
- 附加结构事件：重建规则以携带 event 字段，不改变其余字段。
- 按类型构造规则（不含事件）。
- 从单个 JSON rule 对象解析为 `<rule>`。
