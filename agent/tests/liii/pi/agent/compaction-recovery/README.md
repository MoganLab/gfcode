# (liii pi agent compaction-recovery) 模块函数索引

`(liii pi agent compaction-recovery)` 为模型请求提供上下文超限后的有限压缩与重试恢复。

使用时导入：

```scheme
(import (liii pi agent compaction-recovery))
```

## 函数索引

- `pi-request-with-overflow-recovery` - 超限时压缩上下文并最多重试一次请求

## 测试文件

- `pi-request-with-overflow-recovery-test.scm` - 覆盖压缩重试、摘要失败和非结构化错误
