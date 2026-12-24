# (gfcode app interactive handler) 模块函数索引

`(gfcode app interactive handler)` 提供交互模式消息处理器（Handler）适配与构造。

使用时导入：

```scheme
(import (gfcode app interactive handler))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- 测试接缝：构造同步执行的 agent handler，与生产路径共用同一套
- 事件翻译（make-tui-emit），runner 可注入 mock 以避免真实后台线程；
- 执行时用 app 会话内当前 thinking level 覆盖 cfg（与后台 worker 路径一致）
