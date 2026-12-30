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

会话在请求携带的 `run-isolated` 窗口内执行：窗口同时抑制自动注入、开启 guard 只读叠加层（见 [policy/README.md](../policy/README.md)），并设置状态栏 `review-mode`：手动 `/review` 为 `🔍 review`，`/review --auto` 为 `🔍 review --auto · round N`（随轮次递增）；窗口退出（含异常）时清除该状态并恢复自动注入，主会话与降级重试都受同一约束。无 UI 宿主时跳过状态栏更新。

`/review --auto` 的 `review-mode` 状态栏按轮递增显示 `🔍 review --auto · round n`（从 round 1 起）：每次只读审查进入隔离窗口时递增一轮，同轮 fallback 重试在同一窗口内不重复计数；每次执行 `/review --auto` 重新从 round 1 开始。状态文案随 `review-mode` 状态下发，前台按与 `plan-mode` 一致的规则弱化首个 `·` 起的后缀为 dim，模式名称 `🔍 review --auto` 保持原色。

`/review --auto` 返回 `review-auto-request`（见 `(liii pi code core extension-result)`），携带修复会话基础配置、带 best 模型钩子的审查配置、`run-isolated` 只读审查窗口以及 `runner` 执行过程。TUI worker 识别该类型后调用 `runner(session-file, emit, report)` 运行 `run-code-review-auto`：每轮审查在隔离只读窗口内完成并通过 `report 'review text` 投递报告（持久化到主会话但不弹预览）；若有 `CRITICAL`/`HIGH` 则退出窗口，在正常可写会话中执行 `pi-review-fix-prompt`，完成后自动复审；最多 5 次修复和 6 次审查，错误、非 JSON 结果或中止时提前停止。普通 `/review`（不带 `--auto`）保留原预览与人工选择流程。

运行中切换模式（无需 Esc）：Review 任务活动期间且队列忙碌时，前台 `pi-app-try-review-control!` 把无参 `/review`、`/review --auto` 分别写为 `(switch . #f)`、`(switch . #t)` 到独立的 `review-control-chan`（经扩展上下文 `extra` 的 `review-control-chan` 传给命令），不派发新 worker job、不作为 steering/follow-up 注入、不发中止信号。写入成功后状态栏即时反映用户当前选择的模式（手动为 `🔍 review · /review --auto: switch to auto`，自动为 `🔍 review --auto · round N · /review: switch to manual`），并 flash `Switched to manual review.` / `Switched to auto review.`；模式名称保持原色，轮次与切换提示弱化；发送失败时保留原模式与原状态栏。前台独立保存用户选择与当前轮次：连续切换以最后一次成功选择为准，后台下发的旧模式文案不回退用户选择，同一轮内反复切换不重置轮次，初始手动切到自动时显示 round 1。修复期间（存在 `review-fix` 状态）隐藏 `review-mode`，仅保留 `🔧 Fix n/total`，切换通过 flash 反馈。窄屏优先隐藏反向切换提示，恢复宽屏后重新显示。修复策略仍在审查决策点执行：自动路径在每轮审查 `decide` 前排空控制通道，以最后一条为准；收到切手动指令时复用当前审查 findings 调用 `%present` 进入人工预览并停止自动修复，不重新审查、不重置轮次计数。手动路径的 `%present` 在打开预览前排空控制通道，收到 `(switch . #t)` 时跳过预览，直接按 `pi-review-auto-selection` 选择高优问题并发送修复提示词。此外，人工修复选择菜单新增了“切换到 /review --auto 自动修复高优问题”选项，以及明确的“不修复，结束审阅”入口（直接结束本次 Review，不重开报告预览），菜单默认高优修复项；按 Esc 返回报告阅读器（显示 `Esc back`），不触发全局 abort，也不会因放置超时提前结束。任务结算（`agent_settled` 与 `error`）时前台清除 Review 活动标志、用户选择、轮次、`review-mode` 状态并排空 Review 控制通道，避免残留指令影响下一次 Review。

手动选择修复后（`pi-review-preview` 返回合法的非空 `(原编号 . finding)` 列表且未中止）：

- 使用 `(pi-review-fix-prompt selected :progress? #t)` 生成追加 FIX 进度协议的提示词，并以 `'follow-up #t` 调用 `send-user-message!`。
- 只有发送调用正常完成后才调用 `(review-fix-todo 'start host selected)` 发布初始 Todo；`send-user-message!` 返回 `#f`（如 `--no-session`）仍视为成功入队。
- `present` 返回时不结算 Todo；后续由 `turn_end` 更新进度、`agent_end` 结算并清理。
- 发送或状态构造异常时通过 `(review-fix-todo 'clear host #f)` 清理，并把异常交还给 worker 错误边界。
- 未选择、取消预览、选择结构非法或选择「重新审阅」（返回 `rerun-review`）时不发送消息也不创建 Todo。CLI 不启用该 Todo。

交互式 `/review --auto` 在存在扩展 UI 时按轮接入 Fix Todo（无 UI 或 CLI 路径不启用）：

- 只在 `pi-review-auto-selection` 返回高优 selection 且实际进入可写 Fix 阶段时创建，直接使用原始 `(原编号 . finding)` 列表，不反向解析提示词；第 6 次复审只报告问题、不创建 Todo。
- 每轮通过 `run-code-review-auto` 的 `:run-fix-round` 装饰入口执行：以 `(pi-review-fix-prompt selection :progress? #t)` 驱动两参数 `run-fix`，提示词与执行逻辑复用现有默认路径。
- 通过包装自动路径的 `fix-emit` 观察 Fix 的 `turn_end` 与 `agent_end`：原事件及其参数随后原样转发一次，观察异常被吞掉且不影响投递；只读 Review 的 `review-emit` 不包装。
- 每轮 Fix 结束、失败、Provider 异常或中止时，在 `dynamic-wind` 出口结算（中止或未确认项按 `review-fix-todo` 规则处理）并清理 Widget、快照与 Status，确保下一轮只读 Review 前 Todo 已消失。
- 下一轮复审若发现新问题，以新 selection 创建全新批次，不继承上一轮进度。跨轮次隔离与轮次上限由 `review-auto-fix-todo-test.scm` 验证。

交互式 `/review` 默认使用 `all-in-one/best`（仅当本地 `all-in-one.json` 配置了含节点的 `best` 链，否则沿用当前模型）：进入时以 job 携带的 `entry-model` 保存普通模型快照，页脚临时显示 `best`；审查期间手动 `/model` 选模后 `manual?` 置位并立即清除页脚覆盖，后续请求（含 fallback）改用所选模型。手动 `/review` 的主审查与 fallback 共享同一隔离窗口，退出该窗口时调用一次 `restore`；`/review --auto` 的 `isolate` 每轮只负责只读叠加层、自动注入抑制与临时页脚覆盖，不恢复模型，整条命令的 runner 在 `dynamic-wind` 出口统一调用一次 `restore`（恢复进入前模型）。该行为不影响命令行 `--code-review` 与自动审查注入。

## 补充说明（源码注释迁移）

- target 可选：调用方已排空控制通道时传入该快照，避免重复排空吞掉在切换处理期间入队的 `/review --auto` 等后续指令。
- 独立审查会话在抑制窗口内执行：首轮 injector 不消费历史编辑快照；同时开启 guard 只读叠加层（工作区内禁止 edit/write）。`dynamic-wind` 保证异常/中止后两者都恢复。
- 从扩展上下文取 Review 控制通道（前台 `/review` 与 `/review --auto` 写入）。排空 Review 控制通道返回最新请求的目标模式：`'auto` = 切到 `--auto`，`'manual` = 切到手动，`'none` = 无切换；连续切换以最后为准。
- 运行期切到手动模式：排空控制通道一次，若最终为 `(switch . #f)` 则把该快照 target 传入 `%present` 展示预览，避免 `%present` 重复排空吞掉切换处理期间入队的 `/review --auto` 等后续指令；返回 `'manual` 停止自动循环。无切换或切到 auto 返回 `#f` 继续。若人工预览选择「重新审阅」（`%present` 返回 `rerun-review`），则返回 `'rerun-review` 沿自动循环透传给 worker，worker 移除原始参数中的 `--auto` 后按原审查范围（文件、ref、staged）调用 handler 重跑手动审阅。
- 仅把 worker CLI 设置的执行限额透传进 parsed；`#f` 表示未设置保持 `run-session-flow` 的缺省回退。worker `--no-session` 透传：auto-review 的修复轮次同样禁用持久化。
