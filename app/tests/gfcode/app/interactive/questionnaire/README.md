# (gfcode app interactive questionnaire)

交互式问卷的请求端口与前台选择器。

- `make-questionnaire-port`：在 worker 中创建等待前台应答的端口。
- `handle-questionnaire!`：显示问题，收集选项或文本并回复原请求。
- `dismiss-questionnaire!`：关闭匹配的选择器，恢复编辑器输入。
