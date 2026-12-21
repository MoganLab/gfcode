# (gfcode question questionnaire) 单元测试

验证 `question/gfcode/question/questionnaire.scm` 导出的 `questionnaire-definition`
工具定义与 question 工具执行行为。

从仓库根目录运行：

```bash
gf test question/tests/gfcode/question/questionnaire
```

- `questionnaire-definition-test.scm` - 工具定义与 schema
- `execute-test.scm` - 经核心 execute-tool-call 分发的选择、自定义、取消与非法输入
