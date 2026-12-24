# (gfcode app interactive app-selection) 模块函数索引

`(gfcode app interactive app-selection)` 提供独立于 jobs-chan 的“最新请求选择”通道发布辅助（latest-wins）。

使用时导入：

```scheme
(import (gfcode app interactive app-selection))
```

## 函数分类索引

- `pi-app-publish-request-selection!` - 发布一次完整请求选择快照到 request-selection-chan

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- 发布一次完整请求选择快照到 request-selection-chan（latest-wins）：
- 发布前先排空通道内未消费的旧快照，保证连续切换 A-\>B-\>C 时下一次请求只看到 C。
- /model 与 /thinking 共用此出口，避免较早的 /model 快照覆盖较新的 /thinking 快照。
- 发布不得长时间阻塞 TUI；通道关闭等异常以错误卡片提示，不静默吞掉。
- 先排空旧快照：latest-wins
