# (gfcode app interactive session-selector) 模块函数索引

`(gfcode app interactive session-selector)` 提供历史会话选择器组件（Session Selector）。

使用时导入：

```scheme
(import (gfcode app interactive session-selector))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- 会话在选择器生命周期内不变，消毒并小写化的搜索文本按会话缓存，
- 避免每次按键对大文本重复小写化
- 搜索输入框光标位置：渲染时搜索行位于第 6 行（0 基），
- 行首为 "\> " 前缀，故列偏移为 2 + 搜索文本显示宽度
- （与 model/thinking 选择器同构，供 TUI 内嵌渲染定位硬件光标）
- 一次渲染内所有行共用同一 now，避免逐行重复读取系统时间
- 默认 recent（最后活动时间降序）；当前无 parent 概念，故不采用上游 threaded 默认
