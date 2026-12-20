# (gfcode view preview)

`make-markdown-preview` 和 `make-diff-preview` 分别将 Markdown 和统一 diff 的原始行列表构造成只读 TUI 组件。调用方提供终端、标题和退出回调，不依赖 Pi 应用状态。两个组件共享宽度缓存、折行、滚动、翻页和退出逻辑，diff 不折叠、不截断。

`make-diff-preview` 将差异按文件拆分，上方显示选中文件的差异，下方固定最多 5 行带全局编号的文件列表和总统计。`↑` / `↓` 切换文件，`j` / `k` 滚动正文，`v` 切换选中 `.md` 文件的工作区全文。传入 `:toplevel` 仓库根目录后 `v` 才能读取文件。`v` 全文模式复用 `make-markdown-preview` 的 Markdown 高亮、表格对齐与折行逻辑，与直接 `gf view 文件.md` 显示一致；布局随终端宽度更新缓存，Markdown 解析失败时回退纯文本。

`gf view` 使用独立阅读模式。扩展预览和执行中的 `/plan` 使用嵌入模式，继续或取消后由调用方处理后续交互。
