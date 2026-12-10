# (gfcode code-review request) 模块函数分类索引

`(gfcode code-review request)` 提供代码审查会话执行前的请求准备逻辑：收集变更文件、构造提示词和审查参数。审查会话的只读约束改由 guard 临时叠加层负责（见 [policy/README.md](../policy/README.md)），本模块不再包装 `execute-tool-call`，也不再裁剪工具列表。

使用时导入：

```scheme
(import (gfcode code-review request))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc pi-prepare-code-review
gf doc pi-code-review-parsed
```

## 函数分类索引

### 请求准备

- `pi-prepare-code-review` - 收集变更并构建可复用的审查请求
- `pi-code-review-parsed` - 构造含默认审查系统提示词的参数
