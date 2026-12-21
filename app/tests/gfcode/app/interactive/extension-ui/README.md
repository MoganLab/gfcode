# (gfcode app interactive extension-ui)

- `make-extension-ui` 将 worker 的选择、编辑、状态与组件请求转发给前台；注入问卷端口后额外暴露 `questionnaire`（转发题目并返回前台原始回答或 `#f`）与 `has-questionnaire`（返回 `#t`）两项，供扩展探测能力并复用底层问卷交互。
- `handle-extension-ui!` 在前台处理请求；选择、编辑和预览结果经回答通道返回，不提交聊天消息。`preview` 使用 `(gfcode view preview)` 的只读 Markdown 组件，`plan.md` 自动选择高度，其他标题默认半屏。`plan.md` 与 Code Review 预览不可取消（Esc/Ctrl+C 被忽略），只能 Enter 继续；其他预览仍可 Esc/ctrl-c 取消。忙时只读预览接管 Esc：只交给预览处理，不触发全局任务中止。
