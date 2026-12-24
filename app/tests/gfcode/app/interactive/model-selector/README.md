# (gfcode app interactive model-selector) 模块函数索引

`(gfcode app interactive model-selector)` 提供模型切换选择器组件（Model Selector）。

使用时导入：

```scheme
(import (gfcode app interactive model-selector))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- 排序键：provider 与 id 用 \\x0; 分隔，避免 id 内含 / 造成复合键歧义
- 排序（对齐上游 sortModels）：当前模型最前，默认模型次之，其余按 provider/id
- 搜索文本（对齐上游 getModelSelectorSearchText）：provider 前缀复合引用优先
- 对齐上游：有查询时选中置顶（最佳命中），清空查询时保持原选中位置
