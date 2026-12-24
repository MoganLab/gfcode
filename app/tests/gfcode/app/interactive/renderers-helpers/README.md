# (gfcode app interactive renderers-helpers) 模块函数索引

`(gfcode app interactive renderers-helpers)` 提供工具渲染器共享的低层助手：
参数取值与结果文本提取，供 renderers 与 question-renderer 复用。

使用时导入：

```scheme
(import (gfcode app interactive renderers-helpers))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

- 参数取值：`get-tool-arg`、`key-matches?`
- 结果文本提取：`extract-result-text`

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- 判断键是否匹配 (兼容 string 与 symbol)
- 安全获取 alist 中的参数
- 从多种可能的工具返回结果结构中提取纯文本内容
