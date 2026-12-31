# (gfcode app interactive extension-ui)

- `extension-ui-queue-test.scm`：前台选择器占用时按 FIFO 等待，选择器完成后自动展示 question；退出时结算等待请求。
- `make-extension-ui` 将 worker 的选择、编辑、预览、状态与组件请求转发给前台，并暴露通用 `custom` 接口 `(custom factory-name args)`：发送 `extension_custom` 事件并等待前台回答，返回原始答案或 `#f`。问卷交互使用工厂名 `"questionnaire"`，参数形如 `(list (vector->list questions))`。
- `handle-extension-ui!` 在前台处理请求；选择、编辑和预览结果经回答通道返回，不提交聊天消息。`preview` 使用 `(gfcode view preview)` 的只读 Markdown 组件，`plan.md` 自动选择高度，其他标题默认半屏。`plan.md` 与 Code Review 预览不可取消（Esc/Ctrl+C 被忽略），只能 Enter 继续；其他预览仍可 Esc/ctrl-c 取消。`plan.md` 全屏时隐藏应用页脚与扩展状态栏，回收的空间用于正文；切回半屏或退出预览后恢复。忙时只读预览接管 Esc：只交给预览处理，不触发全局任务中止。`widget` 请求可携带可选 `options` alist，`(placement . aboveEditor)` / `(placement . belowEditor)` 决定 Widget 渲染在输入框上方或下方；缺省或未知 placement 归入旧式底部区域，保持旧调用布局不变。传 `#f` 时无论是否携带 placement 都彻底删除。`select`/`editor` 额外支持可选 `options` alist（位置不限，也可与回答通道参数同时出现）：传入 `((escape . #f))` 时隐藏 `Esc cancel` 提示并忽略 Esc；传入 `((escape-hint . "Esc back"))` 可自定义底部 Esc 提示；传入 `((escape-no-abort . #t))` 时主循环在全局 abort 之前交给组件消费 Esc（按 Esc 回传 `#f`，适用于 Review 菜单返回报告阅读器）；传入 `((timeout . #f))` 时后台忽略默认 5 分钟超时持续等待用户回答，但每 200ms 轮询检查 `pi-aborted?`，且能区分退出清理的关闭 dismiss（发送专用关闭标记）与普通 Esc 的 `#f`：前者（及全局中止、回答通道关闭）抛出 `extension-ui-cancelled` 终止请求，避免 Review 菜单把退出 dismiss 当作 Esc 回报告并重新挂起预览；仅真正接收超时才继续轮询，其他意外通道异常直接向上抛出。Review 预览捕获 `extension-ui-cancelled` 并在中止时直接结束返回 `#f`，不再循环重开预览。
- `status` 写入时对 `plan-mode` 与 `review-mode` 状态应用共享的弱化配色：保留首个 `·` 前的模式名称原色，其后后缀以 `%fg-dim` 着色并末尾 `%ansi-reset` 复位，避免串染后续行；其他状态栏原样存储。`review-mode` 由前台 `review-control` 集中管理：用户切换后前台直接写入选定的模式文案，后台下发的 `review-mode` 仅用于同步当前轮次，不回退用户最新选择；修复期间（存在 `review-fix` 状态）隐藏 `review-mode`，仅保留 `🔧 Fix n/total`；任务结算时清除。窄屏裁剪由 `fit-status-lines` 处理。
- `plan-mode` 由前台 `plan-control` 集中管理：生成期间 `/plan`、`/plan --auto` 控制指令投递成功后立即写入目标模式文案（`📝 plan` / `📝 plan --auto`），不等待后台事件；后台下发的 `plan-mode` 状态到达时回显同模式、阶段转换时交还后台文案，且不回退用户最新选择。窄屏裁剪由 `fit-status-lines` 处理。

## 补充说明（源码注释迁移）

- widget 适配器透传可选 options：旧调用继续发送 (title value)，
- 新调用追加 ((placement . aboveEditor)) 形成 (title value options)，
- 事件仍为 (extension\_ui widget title value options)。
- 通用 custom UI 请求：只跨通道携带请求 ID、工厂名与可序列化参数，
- 事件为 (extension\_custom id factory-name args)，回传原始答案值或 #f。
- 记录实例不跨 go 会话传递（不同会话的类型标记不保证相等）。
- widget 请求可携带可选 options alist，其余请求忽略它
- 组件工厂注册表：前台会话启动时注册，按工厂名解析构造过程。
- make 过程接收 (args reply)，reply 回传答案值或 #f，返回 <extension-component>。
- 将 <extension-component> 适配为 (liii tui component) 组件：render/handle-input
- 委托给记录字段；component-data 携带 (extension-custom cursor-position)。
- 处理通用 custom UI 请求：解析工厂，构造组件并挂载为活动选择器，
- 用户完成后经 answers 回传原始答案向量或 #f。
- 后台对话框完成后，若 /view 阅读器被挂起则恢复
- 退出清理：若活动选择器是扩展自定义组件，触发其 done 回调结算 #f，
- 避免遗留挂起的后台请求。返回是否触发了结算。
