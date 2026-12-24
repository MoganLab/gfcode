# (gfcode code-review flow) 模块函数分类索引

`(gfcode code-review flow)` 提供代码审查的 CLI 执行流程：收集变更、构造审查参数、驱动会话并结算报告，含单次 fallback 与终端/json/verbose 三种输出模式。整个会话（含 fallback 重试）都在 guard 只读叠加层窗口内执行（见 [policy/README.md](../policy/README.md)），会话直接使用原配置，不再包装 `execute-tool-call`。

使用时导入：

```scheme
(import (gfcode code-review flow))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc run-code-review-flow
```

## 函数分类索引

### CLI 流程入口

- `run-code-review-flow` - 执行单次代码审查流程，支持终端展示、JSON 事件与 verbose 三种模式
- `run-code-review-auto` - 执行自动修复闭环：最多 5 次修复与 6 次审查（第 6 次为最后一次修复后的复审）。审查在 `isolate`（只读叠加层与自动注入抑制）窗口内运行并使用 `review-cfg`；修复在窗口外使用 `cfg` 调用 `pi-review-fix-prompt`，复审重新调用 `prepare` 重新收集同一比较范围的最新变更（自动复审保持原始审查模式，不会退化为文件审查）。可通过 `:review-cfg`、`:isolate`、`:report`、`:prepare`、`:run-review`、`:run-fix` 注入测试或宿主行为；`:run-fix-round` 可注入单轮装饰器 `(round selection run-fix)` 包装每轮 Fix，默认保持 `(run-fix round (pi-review-fix-prompt selection))`，`run-fix` 始终为 `(round prompt)` 两参数；`:decide` 注入审查结果决策回调 `(round result)`，返回 `'manual` 时停止自动修复循环并交调用方手动处理当前审查结果（不重新审查、不重置修复轮次计数）


## 补充说明（源码注释迁移）

- 每次成功审查都先评估手动切换决策，避免在自动选择为空（仅 MEDIUM/LOW）或达到修复轮次上限时提前退出而忽略切换请求；`%present` 会妥善处理空 findings。
