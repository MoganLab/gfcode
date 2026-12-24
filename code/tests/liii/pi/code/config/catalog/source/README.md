# (liii pi code config catalog source)

模型目录来源识别，导出以 `%` 前缀属内部使用。

- `%source-models` - 来源模型列表
- `%source-relative-name` - 来源相对名

## 设计说明

- `#f` 表示其他来源；空列表表示同步目录为空，不能再向其他来源查找。
