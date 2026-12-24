# (gfcode app interactive completion-jobs)

`make-completion-jobs` 创建会话独占的调度器。`request` 返回新序号，`cancel` 废弃当前请求，`poll` 非阻塞返回 `(序号 状态 候选 ...)` 或 `#f`，`delay` 给出距离下次调度的毫秒数。`close` 取消并有界等待在途 worker，禁止新请求。

## 补充说明（源码注释迁移）

- The worker receives data, never an editor, menu or application record.
