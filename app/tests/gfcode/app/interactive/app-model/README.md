# (gfcode app interactive app-model) 模块函数索引

`(gfcode app interactive app-model)` 提供应用层 /model 模型切换交互流程。

使用时导入：

```scheme
(import (gfcode app interactive app-model))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。

Review 活动（`review-active?`）或 Plan 状态下确认 `/model` 切换模型时，立即清除页脚临时模型覆盖，并发布带 `model_select` 标记的请求选择快照；普通会话保持原行为。
