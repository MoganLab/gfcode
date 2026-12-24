# (liii pi code config catalog merge)

模型目录合并，导出以 `%` 前缀属内部使用。

- `%merge-model` - 合并模型条目
- `%model-text` - 模型文本

## 设计说明

- `json-set` 只替换已存在的键，绝不追加第二份副本。清理失败可能为一个 Go ID 留下多个路径：只比较受保护键（含存在性），忽略 JSON 对象键序。
- 这四家与 Go 目录一样，仅继承本地已有的三项规格。
