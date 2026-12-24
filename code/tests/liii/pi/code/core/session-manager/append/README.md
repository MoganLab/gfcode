# (liii pi code core session-manager append) 模块函数分类索引

`(liii pi code core session-manager append)` 提供会话条目追加与消息 ID 查找能力。

使用时导入：

```scheme
(import (liii pi code core session-manager append))
```

## 查看函数文档

```bash
gf doc append-session-entry!
gf doc find-last-session-message-id
gf doc append-session-state-entry!
```

## 函数分类索引

### 会话条目追加
- `append-session-entry!` - 追加一条会话条目到会话文件
- `append-session-state-entry!` - 向会话文件追加一条状态记录条目
- `find-last-session-message-id` - 查找会话文件中最后一条消息条目的 ID


## 补充说明（源码注释迁移）

- 追加写入：Windows 下新建文件可能被杀毒/索引短暂锁定导致打开失败，带退避重试（对齐上游 pi 会话写入的容错语义）。header 标识文件本身而非 Pi 条目树中的节点。
- 将状态条目（model_change/thinking_level_change 等）追加到会话文件：id/parentId/timestamp 的生成与消息条目一致，parentId 指向文件中的上一条保证会话文件始终是一条线性链；type 不做白名单校验未知类型由调用方负责，新增状态无需改会话层；业务字段平铺在顶层整条记录用 `json->string` 构造避免人工拼接导致字段值里的引号、反斜杠产生非法 JSON；sfile 为 `#f`（`--no-session`）时静默返回 `#f` 不创建文件。返回新条目 id。
