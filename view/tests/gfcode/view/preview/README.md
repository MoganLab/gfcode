# (gfcode view preview)

`make-markdown-preview` 和 `make-file-preview` 将文本的原始行列表构造成只读 TUI 组件。调用方提供终端、标题和退出回调，不依赖 Pi 应用状态。组件共享宽度缓存、折行、滚动、翻页和退出逻辑。`cancellable?`（默认 `#t`）控制是否响应取消键：为 `#f` 时忽略 Esc、Ctrl+C 与 q，只能 Enter 继续，页脚也不显示取消按键提示。嵌入模式页脚的 `Enter continue` 使用品牌蓝高亮；标题为 `plan.md` 时标题同样使用品牌蓝（保留加粗），其他标题保持原配色。

`make-file-preview` 根据 filename 自动选择渲染器：Markdown 文件复用 `make-markdown-preview` 的 Markdown 专用渲染（含表格对齐）；其余文件调用 highlight 的 `load-definition-for-file` 自动匹配语法定义并高亮，逐行传递状态以正确处理多行字符串与注释；无匹配定义或高亮失败时回退纯文本。终端自带控制序列在渲染前清理。

差异预览组件 `make-diff-preview` 见 `(gfcode view diff-preview)` 目录。

`gf view` 使用独立阅读模式。扩展预览和执行中的 `/plan` 使用嵌入模式，继续或取消后由调用方处理后续交互；plan.md 与 Code Review 预览不可取消，避免误按 Esc 中断流程。

`read-only-preview?` 判定组件是否为只读预览：主循环据此在忙时把 Esc 仅交给预览处理，不发出全局中止信号。

`preview-fullscreen?` 查询 `plan.md` 只读预览当前是否处于全屏：整帧渲染据此在全屏时隐藏应用页脚与扩展状态栏，回收的空间用于正文；其余预览（含 Code Review、`/view` 阅读器）返回 `#f`，布局不受影响。
