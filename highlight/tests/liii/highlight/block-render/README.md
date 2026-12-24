# (liii highlight block-render)

结构事件驱动的块级 ANSI 渲染，导出均以 `%` 前缀属 highlight 域内部使用。

- `%highlight-port-to-ansi-block` - 端口级流式高亮（block 模式）
- `%make-markdown-block-feed` - 构造 Markdown 块级 feed

## 设计说明

- children 声明嵌入语言时，父 fence 不整体计费；开始/结束 fence 是叶子，
  内容递归交给子语言的 block 规则。
- 同一状态机既驱动 cat 的端口输出，也驱动 pi 的 provider 增量；无 theme 时
  交付原始叶子而非编码为 ANSI。
- block 模式：声明了 line-blocks 时按配置切分，否则使用配对结构流。
- 每个事件后检查账本增量：合并进上一条 content 的文本不再产生新事件，也
  必须在此时交付。EOF 收尾时交付最后一次 content 合并产生的增量。
