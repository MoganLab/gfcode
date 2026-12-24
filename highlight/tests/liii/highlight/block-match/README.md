# (liii highlight block-match)

Markdown 代码围栏的逐行匹配辅助，导出均以 `%` 前缀属 highlight 域内部使用。

- `%blank-line?` - 判断是否空行
- `%match-line-block` - 逐行匹配代码块边界
- `%line-block-definitions` - 行块定义
- `%fence-close?` - 判断是否围栏关闭行

## 设计说明

- `%match-line-block` 返回 `(definition captured)`，没有命中返回 `#f`。
- 渲染一个叶子时跨调用延续宿主语言的高亮状态。
