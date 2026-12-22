# (gfcode code-review index) extension 单元测试

验证 `review/gfcode/code-review/index.scm` 导出的 `extension` 工厂。

除 flags、commands、flow 与自动审查 tracker 外，扩展还独立注册 Fix Todo 生命周期的 `session_start`、`turn_end`、`agent_end` 和内部异常清理事件 `review_fix_clear` 监听器；无活动 Fix 批次时这些监听器无副作用。

从仓库根目录运行：

```bash
gf test review/tests/gfcode/code-review
```

- `extension-test.scm` - 扩展加载与行为验证
