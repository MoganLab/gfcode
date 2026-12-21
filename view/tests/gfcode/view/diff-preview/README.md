# (gfcode view diff-preview)

`make-diff-preview` 将统一 diff 渲染为分区只读 TUI 组件：上方显示选中文件的差异，下方固定最多 5 行带全局编号的文件列表和总统计。调用方提供终端、标题和退出回调，不依赖 Pi 应用状态。

- `↑` / `↓` 切换文件，`j` / `k` 滚动正文，空格或 `PgDn` 向下翻页，`PgUp` 向上翻页。
- `v` 切换选中文件的工作区全文；传入 `:toplevel` 仓库根目录后 `v` 才能读取文件。全文模式复用 `make-file-preview` 的自动高亮逻辑，与直接 `gf view 文件` 显示一致。
- 二进制或已删除文件不进入全文模式，保留差异视图；解析失败回退纯文本。

```bash
gf test tests/gfcode/view/diff-preview/
```