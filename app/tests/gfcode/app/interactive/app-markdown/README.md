# (gfcode app interactive app-markdown) 模块函数索引

Markdown 渲染状态机辅助，导出均以 `%` 前缀属 app 域内部使用。

- `%markdown-reset!` / `%markdown-dirty!` / `%markdown-pump!` - Markdown 渲染泵

## 补充说明（源码注释迁移）

- One in-flight snapshot per app. The private reply slot cannot be lost
- to a full agent event channel. Replacing this record detaches old jobs.
- A final block is no longer optional decoration: dropping its
- card here would leave part of the response permanently hidden.
- At most one result applied and one snapshot issued per UI poll.
- Skip at most 16 non-assistant history cards in a poll.
