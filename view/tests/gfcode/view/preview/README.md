# (gfcode view preview)

`make-markdown-preview` 和 `make-diff-preview` 分别将 Markdown 和统一 diff 的原始行列表构造成只读 TUI 组件。调用方提供终端、标题和退出回调，不依赖 Pi 应用状态。两个组件共享宽度缓存、折行、滚动、翻页和退出逻辑，diff 不折叠、不截断。

`gf view` 使用独立阅读模式。扩展预览和执行中的 `/plan` 使用嵌入模式，继续或取消后由调用方处理后续交互。
