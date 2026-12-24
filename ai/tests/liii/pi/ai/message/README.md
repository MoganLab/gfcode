# (liii pi ai message) 模块函数索引

`(liii pi ai message)` 是 Pi 消息与内容块（content block）的聚合入口，导出所有消息与块类型及其序列化、反序列化和多态判定接口。

按单 record 单文件规范，底层各类型也支持独立导入：

- `(liii pi ai message user)` - `<pi-user-message>`
- `(liii pi ai message assistant)` - `<pi-assistant-message>`
- `(liii pi ai message tool-result)` - `<pi-tool-result-message>`
- `(liii pi ai message text-block)` - `<pi-text-block>`
- `(liii pi ai message thinking-block)` - `<pi-thinking-block>`
- `(liii pi ai message tool-call-block)` - `<pi-tool-call-block>`
- `(liii pi ai message image-block)` - `<pi-image-block>`
- `(liii pi ai message block)` - 内容块多态接口

## 函数分类索引

- `pi-message?` - 判断是否为消息 record
- `pi-message-role` - 获取消息角色
- `pi-message->json` - 将消息 record 转换为 JSON 对象
- `json->pi-message` - 将 JSON 对象转换为消息 record

## 序列化补充

- 扩展返回的数据兼容：`pi-message-to-json` 在序列化 `toolResult` 的 `details` 等扩展字段时，允许扩展直接返回 Scheme 的 alist 或 list，而不是已解析的标准 JSON vector/alist 混合结构；与消息顶层固定字段不同，`details` 内部的键对宿主而言是不透明的（opaque），宿主只负责尽力归一化为可 JSON 序列化的值而不解释其含义。
