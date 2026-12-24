# (liii pi code modes verbose common) 模块函数索引

verbose 模式共用的消息归一化辅助，导出均以 `%` 前缀属 verbose 域内部使用。

- `%substring-index` - 子串索引
- `%prop-ref` - 属性取值
- `%normalize-message` - 把 message 字段归一化为 alist
- `%prop-string` - 取字符串属性

## 设计说明

- `%normalize-message` 把事件里的 message 字段归一化为 alist：emit 传入的可能是 `<pi-assistant-message>`/`<pi-user-message>` record（JSON 序列化路径由 `%normalize-json-value` 处理，本模块需自行转换）。
