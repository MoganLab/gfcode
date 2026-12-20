# (gfcode code-review format) 模块函数分类索引

`(gfcode code-review format)` 提供代码审查发现问题列表的 Markdown 格式化能力。

使用时导入：

```scheme
(import (gfcode code-review format))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc pi-format-review-findings
```

## 函数分类索引

### 审查结果格式化

- `pi-format-review-findings` - 生成 CLI 文字报告
- `pi-review-numbered-findings` - 按严重程度稳定排序并从 1 开始编号
- `pi-review-markdown` - 将编号列表渲染为 Preview 的统计摘要和详情
