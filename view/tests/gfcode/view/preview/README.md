# (gfcode view preview)

`make-markdown-preview` 和 `make-diff-preview` 分别将 Markdown 和统一 diff 的原始行列表构造成只读 TUI 组件。调用方提供终端、标题和退出回调，不依赖 Pi 应用状态。两个组件共享宽度缓存、折行、滚动、翻页和退出逻辑，diff 不折叠、不截断。

`make-diff-preview` 将差异按文件拆分，上方显示选中文件的差异，下方固定最多 5 行带全局编号的文件列表和总统计。`↑` / `↓` 切换文件，`j` / `k` 滚动正文，`v` 切换选中 `.md` 文件的工作区全文。传入 `:toplevel` 仓库根目录后 `v` 才能读取文件。

`gf view` 使用独立阅读模式。扩展预览和执行中的 `/plan` 使用嵌入模式，继续或取消后由调用方处理后续交互。
