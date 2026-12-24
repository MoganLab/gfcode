# (gfcode code-review index) extension 单元测试

验证 `review/gfcode/code-review/index.scm` 导出的 `extension` 工厂。

除 flags、commands、flow 与自动审查 tracker 外，扩展还独立注册 Fix Todo 生命周期的 `session_start`、`turn_end`、`agent_end` 和内部异常清理事件 `review_fix_clear` 监听器；无活动 Fix 批次时这些监听器无副作用。

从仓库根目录运行：

```bash
gf test review/tests/gfcode/code-review
```

- `extension-test.scm` - 扩展加载与行为验证


## 补充说明（源码注释迁移）

- 扩展注册顺序：1. 注册 flags；2. 注册 commands；3. 注册 validator；4. 注册 flow；5. 自动审查生命周期（`tool_execution_end` 只记成功编辑，`turn_end` 固化快照，下一次 agent 请求前注入一次并清空）；5b. 手动修复 Todo 生命周期与上方自动审查 tracker 分离；6. 注册 prompt injector（自动审查默认启用对齐 pi-code-review；消费上一 turn 的编辑快照一次性；`--code-review` 独立审查期间由 interactive 模块置位抑制标志避免历史快照重复注入）。
