# (liii pi code config model-files)

模型文件系统的读取辅助，导出均以 `%` 前缀属 config 域内部使用。

- `%model-json-name?` - 判断目录项是否为模型 JSON 文件（以 `.json` 结尾且不是裸 `.json`）
- `%find-model-file-by-id` - 按 id 在 `models/<p>/` 下查找模型条目
- `%model-file` - 读取单个模型文件

## 设计说明

- `path` 是否为目录先要求存在，避免对缺失路径取 stat。
- 递归收集 `models/<p>/` 下所有 `.json` 文件的相对路径（相对 `models/<p>/`，保留 `.json` 后缀与中间子目录斜杠），跳过 `.` 与 `..`。
- 列出 `models/<p>/` 下的模型 id（递归子目录、去 `.json` 后缀、保留子目录斜杠，使含斜杠 id 的模型文件也能被目录枚举发现）。
- 读 `models/<p>/<m>.json`，缺失返回 `#f`，语法错告警后回退按 id 查找。gfcode-go-cn 的分层文件和旧的平铺文件均以内容中的原始 id 为准。
