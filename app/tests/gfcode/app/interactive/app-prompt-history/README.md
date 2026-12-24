# (gfcode app interactive app-prompt-history)

- `pi-app-seed-prompt-history!` — 把会话目录里的 user 提问灌进编辑器历史（幂等，重复调用不再读盘）。

## 补充说明（源码注释迁移）

- 磁盘侧早停上限与编辑器历史容量同口径（make-editor 默认 :history-size）
- 新到旧去重：同一文本只保留最新一份
- 灌入：先把磁盘提问按旧到新 push，再把内存条目按旧到新重推回栈顶。
- history-push! 是头插、只与栈顶去重、每次调用都 history-reset!，
- 所以顺序必须是先旧后新；灌入发生在首次按 Up 之前，此时历史浏览索引
- 必为未进入状态，history-reset! 无副作用。
- 内存条目恒在磁盘条目之前；磁盘里已被内存覆盖的文本不再重复入栈。
- (liii tui) 不导出 entries 的写访问器，编辑器原有的内存条目无法删除，
- 重推后它们留在历史最旧端（超出容量时优先被裁剪）。
- 把磁盘提问灌进编辑器历史。
- 返回 #t 表示本次完成了灌入流程（:session-dir 为 #f 时不读盘、历史不变），
- 重复调用直接返回 #f。
