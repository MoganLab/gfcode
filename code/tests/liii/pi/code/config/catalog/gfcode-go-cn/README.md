# (liii pi code config catalog gfcode-go-cn)

gfcode-go-cn 目录写入，导出以 `%` 前缀属内部使用。

- `%go-write!` - 写入 gfcode-go-cn 目录

## 设计说明

- `/model` 先按供应商白名单装配；缺省的内置目录不含 gfcode-go-cn。
- 写入器按完成顺序逆序累积 ID；保留用户顺序，再按目录顺序补齐。不沿用旧路径：写入器按 ID 合并旧副本，目标替换成功后才清理。
- 冒号不能用于 Windows 文件名；先转义 `%`，避免与字面量 `%3A` 冲突。
