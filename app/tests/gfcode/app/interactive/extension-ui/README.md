# (gfcode app interactive extension-ui)

- `extension-ui-queue-test.scm`：前台选择器占用时按 FIFO 等待，选择器完成后自动展示 question；退出时结算等待请求。
- `make-extension-ui` 将 worker 的选择、编辑、预览、状态与组件请求转发给前台，并暴露通用 `custom` 接口 `(custom factory-name args)`：发送 `extension_custom` 事件并等待前台回答，返回原始答案或 `#f`。问卷交互使用工厂名 `"questionnaire"`，参数形如 `(list (vector->list questions))`。
- `handle-extension-ui!` 在前台处理请求；选择、编辑和预览结果经回答通道返回，不提交聊天消息。`preview` 使用 `(gfcode view preview)` 的只读 Markdown 组件，`plan.md` 自动选择高度，其他标题默认半屏。`plan.md` 与 Code Review 预览不可取消（Esc/Ctrl+C 被忽略），只能 Enter 继续；其他预览仍可 Esc/ctrl-c 取消。`plan.md` 全屏时隐藏应用页脚与扩展状态栏，回收的空间用于正文；切回半屏或退出预览后恢复。忙时只读预览接管 Esc：只交给预览处理，不触发全局任务中止。`widget` 请求可携带可选 `options` alist，`(placement . aboveEditor)` / `(placement . belowEditor)` 决定 Widget 渲染在输入框上方或下方；缺省或未知 placement 归入旧式底部区域，保持旧调用布局不变。传 `#f` 时无论是否携带 placement 都彻底删除。
- `status` 写入时对 `plan-mode` 与 `review-mode` 状态应用共享的弱化配色：保留首个 `·` 前的模式名称原色，其后后缀以 `%fg-dim` 着色并末尾 `%ansi-reset` 复位，避免串染后续行；其他状态栏原样存储。`review-mode` 由前台 `review-control` 集中管理：用户切换后前台直接写入选定的模式文案，后台下发的 `review-mode` 仅用于同步当前轮次，不回退用户最新选择；修复期间（存在 `review-fix` 状态）隐藏 `review-mode`，仅保留 `🔧 Fix n/total`；任务结算时清除。窄屏裁剪由 `fit-status-lines` 处理。
- `plan-mode` 由前台 `plan-control` 集中管理：生成期间 `/plan`、`/plan --auto` 控制指令投递成功后立即写入目标模式文案（`📝 plan` / `📝 plan --auto`），不等待后台事件；后台下发的 `plan-mode` 状态到达时回显同模式、阶段转换时交还后台文案，且不回退用户最新选择。窄屏裁剪由 `fit-status-lines` 处理。
