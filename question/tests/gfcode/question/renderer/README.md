# question 渲染与交互组件测试索引

- `gfcode/question/renderer/`：调用标题分段、结果摘要行与结果文本提取。
- `gfcode/question/interactive/`：交互问卷 `extension-component` 构造与按键交互。

## renderer 设计说明

`renderer` 对齐 pi questionnaire 的 `renderCall` / `renderResult`：从工具
结果中提取 `details.answers` / `details.cancelled` 生成可读摘要；缺
`details` 时返回 `#f` 交通用文本降级。

- `format-question-call-segments`：粗体 `"question"` + muted 题数 + muted
  `(标签列表)`；标签缺失回退到问题 id，缺省题数回退为 0。
- `format-question-result-lines`：取 `details.answers` /
  `details.cancelled`；取消显示 `"Cancelled"`；否则每行一项答案。缺
  `details` 返回 `#f` 交文本降级。
- `%format-question-answer`：选项答案 `✓ id: index. label`，自定义答案
  `✓ id: label`。
- `extract-result-details`：从工具结果中取 `details` 字段，兼容 alist 与
  JSON 字符串键，缺失或损坏时返回 `#f`。
- `extract-result-text`：从多种可能的工具返回结果结构中提取纯文本内容（与
  app `renderers-helpers` 同义，插件内自备，避免反向依赖 app）。
- `get-tool-arg`：安全获取 alist 中的参数，兼容 string 与 symbol 键。
- `%json-bool`：兼容 `#t`/`#f` 与符号 `'true`/`'false`（questionnaire.scm
  直接用符号，JSON 往返后变为 `#t`/`#f`）。
