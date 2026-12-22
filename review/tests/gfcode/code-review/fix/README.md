# (gfcode code-review fix) 模块函数索引

- `pi-review-fix-prompt` — 将所选编号及问题序列化为 JSON，要求 Agent 每项单独验证并追加一个 commit，不改写历史。可选参数 `:progress?` 默认 `#f`（此时提示词与旧版完全一致）；传 `#t` 时追加 `[FIX:编号:START|FIXED|SKIPPED|FAILED]` 进度标记协议，供手动修复 Todo 跟踪。此模块不执行 Git 操作。
