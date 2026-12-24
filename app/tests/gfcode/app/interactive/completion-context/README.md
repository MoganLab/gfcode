# (gfcode app interactive completion-context)

- `completion-context` — 按逻辑行、码点列和触发原因返回补全类型及替换前缀，不查询候选。
- `completion-needs-quotes?` — 判断路径值是否含有会分开 token 的空白或中文标点。

## 补充说明（源码注释迁移）

- Scan code points once; byte indices and terminal cell widths are not columns.
