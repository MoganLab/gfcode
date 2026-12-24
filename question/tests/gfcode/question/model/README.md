# (gfcode question model) 单元测试

定义并测试 question domain 的核心记录类型：题目选项 `<question-option>`、题目 `<question>` 与答案 `<question-answer>`。

本模块把原始工具 JSON 参数的校验、默认值填充、选项/自定义答案构造与 JSON 序列化集中在记录模型与边界转换函数中，对外工具参数、`custom-ui` 可序列化参数及结果 `details` 保持原有 alist/vector 结构。

从仓库根目录运行：

```bash
gf test question/tests/gfcode/question/model/
```

## 函数分类索引

### 题目选项
- `make-question-option` / `question-option?` / `question-option-value` / `question-option-label` / `question-option-description`
- `question-option-from-json` - 从 JSON/alist 校验并构造选项

### 题目
- `make-question` / `question?` / `question-id` / `question-prompt` / `question-label` / `question-options` / `question-allow-other?`
- `question-from-json` / `questions-from-args` - 单题与整批校验构造
- `question->json` / `questions->json` - 转换回工具兼容的 JSON alist/vector

### 答案
- `make-question-answer` / `question-answer?` / `question-answer-id` / `question-answer-value` / `question-answer-label` / `question-answer-was-custom?` / `question-answer-index`
- `question-answer-from-choice` - 由选项索引或自定义文本构造答案
- `question-answer->json` / `question-answer-text` - 序列化与文本摘要

## 设计说明

本模块把原始工具 JSON 参数的校验、默认值填充、选项/自定义答案构造与 JSON
序列化集中在记录模型与边界转换函数中，对外工具参数、`custom-ui` 可序列化
参数及结果 `details` 保持原有 alist/vector 结构。

- `<question-answer>` 的 `was-custom?` 字段区分选项答案与自定义答案；
  选项答案额外携带 `index`（从 1 计），自定义答案 `index` 为 `#f`。
