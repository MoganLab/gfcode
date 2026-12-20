# (gfcode view markdown)

预览和对话共用 Markdown 语法高亮、代码围栏状态和表格布局，输出不含 ANSI 的逻辑行。每行由原文和若干 `(起始字节 长度 样式名)` 组成。

- `%markdown-document-rows`：从完整文档收集全部行，包括首尾和连续空行，不生成对话增量补丁。
- `%worker-markdown-parser`：为增量对话生成各块的补丁，返回已交付字节数、更新行和保留行数。
- `%make-markdown-parser`：供短文本使用的限时解析器，不用于完整文档预览。
