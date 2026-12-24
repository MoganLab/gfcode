# (gfcode app interactive state) 模块函数索引

`(gfcode app interactive state)` 提供交互模式核心 <pi-app> 状态记录与访问器。

使用时导入：

```scheme
(import (gfcode app interactive state))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- browser-login 选择器的私有状态 record（放底层以避免 state → browser-login 循环依赖）
- 安全的 alist 访问：非 pair 或键缺失均返回 #f，避免 (cdr #f) 崩溃
- 安全的 alist 访问：%pi-app-completion 在无补全时为 #f，且 'menu/'context 等
- 键随生命周期动态增减；裸 (cdr (assoc k s)) 在键缺失时会对 #f 取 cdr 崩溃，
- 这里统一兜底：非 pair 或键缺失都返回 #f。
- 编辑器顶边框：开启时占 1 行，渲染时光标行需跳过该行
- ESC 中断信号通道：主线程发送，后台 worker 接收探测
- per-model 思考级别覆盖表（键为 "provider/modelId"），/model 切换时优先于全局默认
- bash 模式：编辑器文本以 ! 开头时边框变绿（对齐 pi isBashMode）
- Ctrl+O 全局工具输出展开状态（对齐 pi toolOutputExpanded）
- id → bash 卡片的关联表（后台事件回填用）
- ! 命令的 ESC 中止信号通道：主线程发送，bash worker 流式轮询点探测
- （与 agent 的 abort-chan 分离：chan 消费互斥，共用会抢信号）
- 测试接缝：注入同步 bash 执行器 (lambda (cmd) (values text exit-code))
- ! 命令结果注入会话上下文的回调 (lambda (command text code))；
- 默认投递 (bash\_record cmd text code) 任务到 jobs-chan 由后台 worker 落盘
- 模型工具调用 id → 可更新卡片；start/update/end 在同一组件上原地推进
- /model 会话内切换：当前 provider/model，随下一条消息生效
- 可用模型列表与默认模型（settings），选择器数据源与 · default 标记
- Ctrl+S 持久化回调 (lambda (provider model-id))
- /resume 会话数据源：无参调用返回 (values current-sessions all-thunk)，
- 由 cli.scm 复用 pi-load-resume-sessions 提供；#f 表示不可用
- \--no-session 模式：会话持久化已禁用，/resume 明确拒绝切换
- 全屏模式的对话记录视口：可滚动，支持 follow 末尾
- 鼠标滚轮滚动加速器：把滚轮事件换算成滚动行数
- steering / follow-up 注入通道（主线程写入，后台 worker 轮询消费）
- 待处理消息显示列表（主线程维护，与通道内容 1:1 同步；
- worker 消费时经 user\_message 事件逐条移除）
- 当前任务的流式 thinking 卡片；结算或下一任务出队时关闭，旧卡片保留
- 当前任务的流式 assistant 正文卡片；块结束、工具开始、结算或出队时关闭，旧卡片保留
- Ctrl+T 思考块全局隐藏标志（对齐上游 hideThinkingBlock）
- 切换后持久化回调 (lambda (hide))，由 cli.scm 接 settings.json 落盘
- 选区状态：包含起始锚点、当前焦点与激活标志（或 #f）
- 瞬态浮层提示（Flash）：包含 (message . expiry-monotonic-millis) 或 #f
- 会话全局 Token 累计统计
- 最近一次整帧渲染的帧与光标位置 (frame-lines cursor)，供 Working
- 动画轻量 tick 基于上帧仅替换边框行（避免每拍重算全帧布局）；
- \#f 表示尚无有效缓存（tick 会回退为整帧渲染）
- 上帧底部 dock 行数（pending + editor + menu + footer）：
- 轻量 tick 据此从帧尾推导 Working 边框行（帧长 - dock 长 + pending 行数）
- 最近一次整帧布局确定的 Working 边框行号（编辑器上边框在帧中的真实下标）；
- busy 时用于轻量 tick 仅刷新该行；idle 或选择器激活时为 #f
- 智能体技能集合与命令启用状态
- 当前渲染帧“跳到最新消息”提示行的屏幕点击热区：(row col width) 或 #f
- 思考等级是否来自用户运行时显式指定（CLI /thinking / Shift+Tab）
- all-in-one 全链故障重试的原地等待状态卡片（#f 表示未在等待）
- 运行中 bash 工具 Elapsed 计时器上次重绘时间戳（#f 表示未在运行/未计时）
- 独立于 jobs-chan 的“最新请求选择”通道（latest-wins）：
- /model 与 /thinking 在模型/思考等级计算完成后发布一次完整选择快照
- (provider model-id thinking-level thinking-level-explicit?)；
- Worker 在每次新 Provider 请求前排空并只应用最后一项，从而实现
- 运行中切模立即对下一次请求生效，而不需要额外的串行任务。
- /exit 命令请求退出主循环的标志：pi-app-submit! 识别 /exit 后置位，
- 主循环每轮顶部检测到即退出，复用与 Ctrl+D 完全一致的退出清理路径
- 跨会话 prompt 历史的来源目录（#f 表示不读盘：--no-session 或
- \--no-prompt-history）；首次按 Up / ctrl-p 时懒加载，读盘后置位 seeded
- 退出统计用的当前会话文件路径：--resume/显式 session-file 启动时由
- make-pi-app 设置，/resume 切换后由 session\_resumed 事件更新；
- 新建/--continue 启动时为 #f，worker 首次处理消息后惰性创建并回投
- session\_file 事件设置。未发消息即退出时保持 #f，不打印退出摘要。
- plan-mode 计划快照：执行中 /plan 回看用，由扩展 widget 事件同步的完整计划行列表
- （#f 表示无可回看）。前台非阻塞阅读直接取此缓存，不向 worker 发请求
- 暂停重新规划意图：执行回看菜单选择“暂停”后置位，agent\_settled 后提交重新规划任务
- 规划专用控制通道：生成期间前台发送模式切换与退出指令，lifecycle 在 agent\_end 前排空
- Review 专用控制通道：审查/修复期间前台发送 /review 与 /review --auto 的模式切换指令，
- interactive 在每轮审查决策点前排空应用
- Review 任务活动标志：extension\_command 执行期间置位，结算或异常时清除
- 瞬态浮层提示（Flash）：包含 (message . expiry-monotonic-millis) 或 #f
