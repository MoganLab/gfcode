# (gfcode app interactive diff-capture) 模块函数索引

本模块只在 TUI agent worker 中观察 `edit` / `write`。通过 `(import (gfcode app interactive diff-capture))` 接入；原工具结果不变。

- `%pi-make-diff-capture`：创建本轮快照状态。
- `%pi-diff-executor` / `%pi-diff-emit`：捕获有界快照，并按工具调用编号发送任务。
- `%pi-diff-finish!` / `%pi-with-turn-diff`：在任务结束后释放本轮观察状态，不等待计算结果。

```bash
gf test app/tests/liii/pi/app/interactive/diff-capture
```

## 补充说明（源码注释迁移）

- On Windows, use a binary port so CRT text mode cannot translate CRLF.
- On POSIX a raw read-string is a single fread rather than a Scheme byte loop.
- Never wait to enqueue optional display data. Closed channels on shutdown
- and optional snapshot errors must not log file contents or fail the tool.
- Remember dropped paths so an earlier snapshot cannot produce a
- partial net count. If even this list overflows, omit the summary.
- write's original result can report success even when the filesystem
- rejects a write. Check metadata without re-reading the content.
- Return the resolved path and the bounded input snapshot. An unreadable
- file still has a key so it can be excluded from the run's net summary.
- Keep the original call outside the observer catches: execute
- once, propagate exceptions, and return the exact result.
- This is an agent-worker-local observer; the existing make-tui-emit and
- tool/extension event contracts do not change. Tools execute serially.
- Optional events must not add backpressure to the agent. If the start
- marker cannot be sent, disable capture for this run rather than orphaning results.
- A private one-slot control channel cannot be full on first finish,
- and doesn't compete for space with snapshots in the shared job queue.
