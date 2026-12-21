# (gfcode view preview)

`make-markdown-preview`、`make-file-preview` 和 `make-diff-preview` 将文本或统一 diff 的原始行列表构造成只读 TUI 组件。调用方提供终端、标题和退出回调，不依赖 Pi 应用状态。三个组件共享宽度缓存、折行、滚动、翻页和退出逻辑，diff 不折叠、不截断。

`make-file-preview` 根据 filename 自动选择渲染器：Markdown 文件复用 `make-markdown-preview` 的 Markdown 专用渲染（含表格对齐）；其余文件调用 highlight 的 `load-definition-for-file` 自动匹配语法定义并高亮，逐行传递状态以正确处理多行字符串与注释；无匹配定义或高亮失败时回退纯文本。终端自带控制序列在渲染前清理。

`make-diff-preview` 将差异按文件拆分，上方显示选中文件的差异，下方固定最多 5 行带全局编号的文件列表和总统计。`↑` / `↓` 切换文件，`j` / `k` 滚动正文，`v` 切换选中文件的工作区全文。传入 `:toplevel` 仓库根目录后 `v` 才能读取文件。`v` 全文模式复用 `make-file-preview` 的自动高亮逻辑（Markdown 专用、highlight 高亮或纯文本），与直接 `gf view 文件` 显示一致；布局随终端宽度更新缓存。二进制或已删除文件不进入全文模式，保留差异视图。Markdown 解析失败时回退纯文本。

`gf view` 使用独立阅读模式。扩展预览和执行中的 `/plan` 使用嵌入模式，继续或取消后由调用方处理后续交互。
