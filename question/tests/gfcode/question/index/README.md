# (gfcode question index) extension 单元测试

验证 `question/gfcode/question/index.scm` 导出的 `extension` 工厂。

从仓库根目录运行：

```bash
gf test question/tests/gfcode
```

- `extension-test.scm` - 扩展加载与注册验证

## 设计说明

`extension` 注册 question 工具（对模型暴露名不变），实现位于
`(gfcode question questionnaire)`。工具不声明 `:default-active?`：是否默认启用
仍由 `config.scm` 的 `resolve-active-tools` 按 TUI 模式决定，避免非交互模式被动
加入默认工具集。执行模式保持 `'sequential`，整批串行避免并发抓占 UI。渲染器
由插件自带：调用标题与结果摘要直接经 `extension-tool-def` 的 `render-call` /
`render-result` 字段暴露，宿主经通用 tool-card 渲染读取。
