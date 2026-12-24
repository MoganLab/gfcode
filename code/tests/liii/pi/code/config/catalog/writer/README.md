# (liii pi code config catalog writer)

模型目录写入器，导出以 `%` 前缀属内部使用。

- `%write-models!` - 写入模型目录
- `%replace-text!` - 替换文本
- `%part?` / `%existing-dir` / `%entries` - 目录项辅助

## 设计说明

- 用枚举而非 `file-exists?`：悬空链接仍占用一个名字。`%scan` 先列出每个目录再列其子项，按逆序重读。
- 保留 JSON 中的原始 ID，名字是单个可移植路径分量。
