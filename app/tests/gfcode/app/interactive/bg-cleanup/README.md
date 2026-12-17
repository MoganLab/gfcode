# (gfcode app interactive bg-cleanup) 模块函数索引

`(gfcode app interactive bg-cleanup)` 提供退出时清理本会话后台任务（gfsh `&` 派生的 detached 进程）的逻辑：读取 `GF_SESSION_DIR` 下的 jobs.json，对合法 pid 直接调 `process-kill-tree` 回收（已退出或不存在的 PID 由库幂等处理，不使用外部命令探测），并在标准终端显示被清理的 pid 与可读命令名（登记的 bash 文本，旧版登记降级 argv；对齐上游 pi 的 `killTrackedDetachedChildren`）。

使用时导入：

```scheme
(import (gfcode app interactive bg-cleanup))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc pi-app-cleanup-bg-jobs!
```

## 函数分类索引

详见当前目录下的单元测试用例。
