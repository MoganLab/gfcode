# (liii pi code core compaction session) 模块函数分类索引

`(liii pi code core compaction session)` 提供会话压缩记录的读写与压缩流程执行能力。

使用时导入：

```scheme
(import (liii pi code core compaction session))
```

## 查看函数文档

```bash
gf doc pi-read-session-entries
gf doc pi-last-compaction-summary
gf doc pi-append-compaction-entry!
gf doc pi-compact-session!
```

## 函数分类索引

### 会话条目读取
- `pi-read-session-entries` - 读取会话文件中的全部条目
- `pi-last-compaction-summary` - 读取会话条目中最近一次压缩的摘要

### 压缩执行
- `pi-append-compaction-entry!` - 向会话文件追加一条压缩记录条目
- `pi-compact-session!` - 对会话文件执行一次压缩流程


## 补充说明（源码注释迁移）

- 条目到上下文消息的映射统一收敛到 session-manager 的单一实现（1201），压缩层不再维护第二份映射副本。只总结当前分支、上次裁剪和上下文编辑之后仍然有效的消息。保留目标大于整个短会话时仍允许手动压缩和服务端超限恢复。
