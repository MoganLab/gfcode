# (gfcode app interactive extension-ui)

- `make-extension-ui` 将 worker 的选择、编辑、状态与组件请求转发给前台；注入问卷端口后额外暴露 `questionnaire`（转发题目并返回前台原始回答或 `#f`）与 `has-questionnaire`（返回 `#t`）两项，供扩展探测能力并复用底层问卷交互。
- `handle-extension-ui!` 在前台处理请求；选择和编辑结果经回答通道返回，不提交聊天消息。
