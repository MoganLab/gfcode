# code-review 模块单元测试

本目录测试 `review/gfcode/code-review/` 下的代码审查扩展库：

- `model/`：交互式 `/review` 默认模型选择（`all-in-one/best`）与模型生命周期 hooks
- `interactive/`：`/review` 命令参数转换、fallback 降级与请求构造
- `review-model-flow-test.scm`：端到端验证 review 默认使用 `best`、运行中手动换模（页脚立即更新）、首个请求前换模、显式切回原模型、`B → A` 连续切换、仅改 thinking 不解除覆盖、单请求末尾换模的可见恢复提示、fallback 用所选模型及中止/异常退出后恢复原模型
- `auto-fix/`：自动修复高优问题筛选与轮次上限
- `fix-state/`：Review Fix 不可变批次状态模型与独立进度协议解析
- `review-auto-model-switch-test.scm`：验证 `/review --auto` 审查轮手动 `/model` 选模后跨审查轮与修复轮保持所选模型、轮末不回弹、命令结束恢复进入前模型且审查轮保持只读
- `review-auto-flow-test.scm`：端到端验证 `/review --auto` 只读审查（`best` + 只读叠加层）与可写修复（原模型 + 无只读叠加层）交替执行、复审、上限 5 次修复/6 次审查与 worker 事件结算
- `review-auto-fix-todo-test.scm`：端到端验证交互式 `/review --auto` 逐轮 Fix Todo 的原编号 selection、FIX 进度协议、跨轮次清理、第 6 次复审不建 Todo，以及失败、异常和中止清理
- `review-mode-switch-test.scm`：验证运行期经 Review 控制通道在 `/review` 与 `/review --auto` 间双向切换（auto→manual 复用当前审查结果进入人工预览、manual→auto 跳过预览按高优自动修复、连续切换以最后为准、修复期间切换在下一轮生效、轮次计数不重置）
- 其余子目录：变更收集、提示词、响应解析、预览、策略叠加层与自动审查注入测试

运行命令：

```bash
gf test review/tests/gfcode/code-review/
```
