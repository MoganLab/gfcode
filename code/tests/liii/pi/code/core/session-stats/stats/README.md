# (liii pi code core session-stats stats)

`<pi-session-stats>` 记录类型与访问器测试。


## 补充说明（源码注释迁移）

- 退出/统计用：本轮 assistant 消息中出现过的模型 id 去重列表（出现序）。会话时长（秒）：头部 timestamp 到最后一条消息 timestamp 的间隔，无消息或时间戳解析失败时为 `#f`。
