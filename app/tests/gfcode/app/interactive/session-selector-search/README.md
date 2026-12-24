# (gfcode app interactive session-selector-search)

会话选择器搜索过滤与分层打分辅助库。

## 导出接口

- `make-session-search-cache`：创建用于缓存消毒并小写化后的会话搜索文本的哈希表。
- `session-selector-filter-sessions`：对会话列表执行 UTF-8 容错过滤与分层打分。

## 补充说明（源码注释迁移）

- 字节级 ASCII 快速小写化：UTF-8 多字节序列不会包含 0x41..0x5A，
- 因此对合法 UTF-8 文本安全，避免 utf8-string-map 构造百万级字符链表。
- 按时间片预算预热未索引会话的 all-messages-text，返回 (warmed . pending?)
