# (liii pi code modes verbose state) 模块函数分类索引

`(liii pi code modes verbose state)` 提供 verbose 模式 turn-box 可变状态的惰性初始化与思考状态槽访问。

使用时导入：

```scheme
(import (liii pi code modes verbose state))
```

## 查看函数文档

```bash
gf doc ensure-message-slots
```

## 函数分类索引

### 状态槽
- `ensure-message-slots` - 惰性补齐 turn-box 的消息缓冲、首行标记与思考状态盒槽位


## 补充说明（源码注释迁移）

- turn-box 结构 `(轮次 消息缓冲 是否已打印过本条消息的行 思考状态盒)`。思考状态盒为 vector `#(active? start-ms last-ping-ms)` 由 ensure 惰性补齐。
- 每个槽位单独补齐：每条 when 只追加一个元素，避免在 turn-box 元素不足时把思考状态盒误置为 `#f`。先确保思考状态槽补齐再访问 cadddr，避免 turn-box 元素不足时抛错；turn-box 非 pair 时返回 `#f`（调用方均已用 `(vector? tb)` 守卫）。
