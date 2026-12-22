# (gfcode code-review interactive) 模块函数分类索引

`(gfcode code-review interactive)` 提供交互式 `/review` 命令的参数转换与 worker 会话请求构造。

使用时导入：

```scheme
(import (gfcode code-review interactive))
```

## 查看函数文档

```bash
gf doc pi-code-review-command
```

## 函数分类索引

### 交互命令

- `pi-code-review-command` - 将 `/review` 参数转换为通用 worker 可执行的审查请求；
  结构化审查失败时经 ctx 的 `fallback-runner` 请求一次降级重试

会话在请求携带的 `run-isolated` 窗口内执行：窗口同时抑制自动注入、开启 guard 只读叠加层（见 [policy/README.md](../policy/README.md)），并设置状态栏 `review-mode` 为 `🔍 review`；窗口退出（含异常）时清除该状态并恢复自动注入，主会话与降级重试都受同一约束。无 UI 宿主时跳过状态栏更新。

`/review --auto` 返回 `review-auto-request`（见 `(liii pi code core extension-result)`），携带修复会话基础配置、带 best 模型钩子的审查配置、`run-isolated` 只读审查窗口以及 `runner` 执行过程。TUI worker 识别该类型后调用 `runner(session-file, emit, report)` 运行 `run-code-review-auto`：每轮审查在隔离只读窗口内完成并通过 `report 'review text` 投递报告（持久化到主会话但不弹预览）；若有 `CRITICAL`/`HIGH` 则退出窗口，在正常可写会话中执行 `pi-review-fix-prompt`，完成后自动复审；最多 5 次修复和 6 次审查，错误、非 JSON 结果或中止时提前停止。普通 `/review`（不带 `--auto`）保留原预览与人工选择流程。

交互式 `/review` 默认使用 `all-in-one/best`（仅当本地 `all-in-one.json` 配置了含节点的 `best` 链，否则沿用当前模型）：进入时保存普通模型快照，页脚临时显示 `best`；审查期间手动切换模型后，后续请求改用所选模型，退出窗口时统一通过 worker 的 `model-restorer` 恢复进入前的模型（含页脚、有效请求配置与会话状态）。该行为不影响命令行 `--code-review` 与自动审查注入。
