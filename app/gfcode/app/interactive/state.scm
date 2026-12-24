;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; <pi-app> 状态层：record 定义与全部字段访问器/修改器集中导出，供 app、render 等子模块共同使用
(define-library (gfcode app interactive state)
  (export %make-pi-app
    pi-app?
    pi-app-term
    %pi-app-term
    pi-app-screen
    %pi-app-doc
    %pi-app-chat
    %pi-app-pending-box
    pi-app-editor
    %pi-app-extension-ui
    %pi-app-editor-set!
    %pi-app-footer
    pi-app-queue
    %pi-app-handler
    pi-app-active-selector
    %pi-app-active-selector-set!
    pi-app-slash-command-menu
    pi-app-completion-menu
    %pi-app-completion
    %pi-app-completion-set!
    pi-app-completion-cwd
    pi-app-completion-query
    %pi-app-completion-jobs
    pi-app-jobs-chan
    pi-app-event-chan
    pi-app-abort-chan
    pi-app-working
    pi-app-thinking-level
    %pi-app-thinking-level-set!
    pi-app-supports-thinking?
    pi-app-available-thinking-levels
    pi-app-default-thinking-level
    %pi-app-default-thinking-level-set!
    %pi-app-on-save-thinking-level
    pi-app-model-thinking-levels
    %pi-app-model-thinking-levels-set!
    pi-app-bash-mode?
    %pi-app-bash-mode?-set!
    pi-app-tools-expanded?
    %pi-app-tools-expanded?-set!
    %pi-app-bash-cards
    %pi-app-bash-cards-set!
    %pi-app-tool-cards
    %pi-app-tool-cards-set!
    %pi-app-pending-bash-count
    %pi-app-pending-bash-count-set!
    %pi-app-pending-bash-cards
    %pi-app-pending-bash-cards-set!
    %pi-app-pending-bash-audit-set!
    %pi-app-pending-bash-audit
    pi-app-thinking-card
    %pi-app-thinking-card-set!
    pi-app-assistant-card
    %pi-app-assistant-card-set!
    pi-app-bash-jobs-chan
    pi-app-bash-abort-chan
    %pi-app-bash-handler
    %pi-app-record-sink
    pi-app-session-name
    %pi-app-session-name-set!
    %pi-editor-top-border
    pi-app-provider
    %pi-app-provider-set!
    pi-app-model
    %pi-app-model-set!
    pi-app-models
    %pi-app-models-set!
    %pi-app-default-model
    %pi-app-default-model-set!
    %pi-app-on-save-model
    %pi-app-supports-thinking?-set!
    %pi-app-available-thinking-levels-set!
    pi-app-resume-sessions
    %pi-app-resume-sessions-set!
    pi-app-no-session?
    pi-app-scroll-view
    pi-app-wheel-accelerator
    pi-app-steering-chan
    pi-app-follow-up-chan
    %pi-app-steering-pending
    %pi-app-steering-pending-set!
    %pi-app-follow-up-pending
    %pi-app-follow-up-pending-set!
    pi-app-hide-thinking?
    %pi-app-hide-thinking?-set!
    %pi-app-on-save-hide-thinking
    pi-app-selection
    %pi-app-selection-set!
    pi-app-selection-set!
    pi-app-selection-clear!
    pi-app-selection-active?
    pi-app-flash!
    pi-app-flash-message
    pi-app-flash-tick!
    pi-app-flash-clear!
    pi-app-tokens
    %pi-app-tokens-set!
    pi-app-rendered-frame
    %pi-app-rendered-frame-set!
    pi-app-dock-length
    %pi-app-dock-length-set!
    pi-app-working-border-row
    %pi-app-working-border-row-set!
    pi-app-skills
    pi-app-enable-skill-commands?
    pi-app-scroll-hint-rect
    %pi-app-scroll-hint-rect-set!
    pi-app-thinking-level-explicit?
    %pi-app-thinking-level-explicit?-set!
    pi-app-recovery-card
    %pi-app-recovery-card-set!
    pi-app-tool-timer-last-tick
    %pi-app-tool-timer-last-tick-set!
    pi-app-tool-timer-last-tick-set!
    pi-app-request-selection-chan
    pi-app-exit-requested?
    %pi-app-exit-requested-set!
    %pi-app-display-jobs
    %pi-app-diff-run
    %pi-app-history-count
    %pi-app-history-count-set!
    %pi-app-diff-run-set!
    %pi-app-markdown
    %pi-app-markdown-set!
    pi-app-session-dir
    pi-app-prompt-history-seeded?
    %pi-app-prompt-history-seeded?-set!
    pi-app-session-file
    %pi-app-session-file-set!
    %pi-app-plan-snapshot
    %pi-app-plan-snapshot-set!
    %pi-app-todos-snapshot
    %pi-app-todos-snapshot-set!
    %pi-app-plan-pause-pending?
    %pi-app-plan-pause-pending?-set!
    pi-app-plan-control-chan
    %pi-app-plan-control-chan-set!
    pi-app-review-control-chan
    %pi-app-review-control-chan-set!
    %pi-app-review-active?
    %pi-app-review-active?-set!
    %pi-app-review-user-mode
    %pi-app-review-user-mode-set!
    %pi-app-review-round
    %pi-app-review-round-set!
    %pi-app-plan-user-mode
    %pi-app-plan-user-mode-set!
    ;; browser-login 选择器的私有状态 record（放底层以避免 state → browser-login 循环依赖）
    %make-browser-login-state
    browser-login-state?
    browser-login-state-id
    browser-login-state-on-close
    browser-login-state-on-url
    ;; 安全的 alist 访问：非 pair 或键缺失均返回 #f，避免 (cdr #f) 崩溃
    pi-completion-assoc-ref
  ) ;export
  (import (scheme base)
    (liii tui component)
    (liii date-time)
    (gfcode app interactive selection)
    (gfcode app interactive headless-login)
  ) ;import
  (begin
    (define-record-type <browser-login-state>
      (%make-browser-login-state id on-close on-url)
      browser-login-state?
      (id browser-login-state-id)
      (on-close browser-login-state-on-close)
      (on-url browser-login-state-on-url)
    ) ;define-record-type

    (define (%pi-app-active-selector-set! app selector)
      (let* ((old (pi-app-active-selector app))
             (data (and (component? old) (component-data old)))
            ) ;
        (when (and (not (eq? old selector)) (headless-login? old))
          (headless-login-close! old)
        ) ;when
        (when (and (not (eq? old selector))
                (pair? data)
                (eq? (car data) 'browser-login)
                (browser-login-state? (cadr data))
              ) ;and
          ((browser-login-state-on-close (cadr data)))
        ) ;when
      ) ;let*
      ((%pi-app-completion-jobs app) 'cancel)
      (%pi-app-completion-set! app #f)
      (set-selector! app selector)
    ) ;define

    ;; 安全的 alist 访问：%pi-app-completion 在无补全时为 #f，且 'menu/'context 等
    ;; 键随生命周期动态增减；裸 (cdr (assoc k s)) 在键缺失时会对 #f 取 cdr 崩溃，
    ;; 这里统一兜底：非 pair 或键缺失都返回 #f。
    (define (pi-completion-assoc-ref s k)
      (let ((p (and (pair? s) (assoc k s))))
        (and p (cdr p))
      ) ;let
    ) ;define

    (define (pi-app-completion-menu app)
      (let ((s (%pi-app-completion app)))
        (pi-completion-assoc-ref s 'menu)
      ) ;let
    ) ;define
    (define (pi-app-slash-command-menu app)
      (let ((s (%pi-app-completion app)))
        (and (pi-app-completion-menu app)
          (let ((ctx (pi-completion-assoc-ref s 'context)))
            (and ctx (eq? (car ctx) 'command))
          ) ;let
          (pi-app-completion-menu app)
        ) ;and
      ) ;let
    ) ;define

    ;; 编辑器顶边框：开启时占 1 行，渲染时光标行需跳过该行
    (define %pi-editor-top-border #t)

    (define-record-type <pi-app>
      (%make-pi-app term screen doc chat pending-box editor active-selector
        completion completion-cwd completion-query completion-jobs footer queue
        handler jobs-chan event-chan abort-chan working thinking-level
        supports-thinking available-thinking-levels default-thinking-level
        on-save-thinking-level model-thinking-levels bash-mode? tools-expanded?
        bash-cards bash-jobs-chan bash-abort-chan bash-handler record-sink
        session-name provider model models default-model on-save-model
        tool-cards resume-sessions no-session? scroll-view wheel-accelerator
        steering-chan follow-up-chan steering-pending follow-up-pending
        thinking-card assistant-card hide-thinking? on-save-hide-thinking
        selection flash tokens rendered-frame dock-length working-border-row
        skills enable-skill-commands scroll-hint-rect thinking-level-explicit
        recovery-card tool-timer-last-tick request-selection-chan exit-requested
        display-jobs diff-run markdown extension-ui history-count session-dir
        prompt-history-seeded? session-file plan-snapshot plan-pause-pending?
        plan-control-chan review-control-chan review-active? review-user-mode
        review-round todos-snapshot plan-user-mode pending-bash-count
        pending-bash-cards pending-bash-audit
      ) ;%make-pi-app
      pi-app?
      (term pi-app-term)
      (screen pi-app-screen)
      (doc %pi-app-doc)
      (chat %pi-app-chat)
      (pending-box %pi-app-pending-box)
      (extension-ui %pi-app-extension-ui)
      (history-count %pi-app-history-count %pi-app-history-count-set!)
      (editor pi-app-editor %pi-app-editor-set!)
      (active-selector pi-app-active-selector set-selector!)
      (completion %pi-app-completion %pi-app-completion-set!)
      (completion-cwd pi-app-completion-cwd)
      (completion-query pi-app-completion-query)
      (completion-jobs %pi-app-completion-jobs)
      (footer %pi-app-footer)
      (queue pi-app-queue)
      (handler %pi-app-handler)
      (markdown %pi-app-markdown %pi-app-markdown-set!)
      (display-jobs %pi-app-display-jobs)
      (diff-run %pi-app-diff-run %pi-app-diff-run-set!)
      (jobs-chan pi-app-jobs-chan)
      (event-chan pi-app-event-chan)
      ;; ESC 中断信号通道：主线程发送，后台 worker 接收探测
      (abort-chan pi-app-abort-chan)
      (working pi-app-working)
      (thinking-level pi-app-thinking-level %pi-app-thinking-level-set!)
      (supports-thinking pi-app-supports-thinking? %pi-app-supports-thinking?-set!)
      (available-thinking-levels pi-app-available-thinking-levels
        %pi-app-available-thinking-levels-set!
      ) ;available-thinking-levels
      (default-thinking-level pi-app-default-thinking-level
        %pi-app-default-thinking-level-set!
      ) ;default-thinking-level
      (on-save-thinking-level %pi-app-on-save-thinking-level)
      ;; per-model 思考级别覆盖表（键为 "provider/modelId"），/model 切换时优先于全局默认
      (model-thinking-levels pi-app-model-thinking-levels
        %pi-app-model-thinking-levels-set!
      ) ;model-thinking-levels
      ;; bash 模式：编辑器文本以 ! 开头时边框变绿（对齐 pi isBashMode）
      (bash-mode? pi-app-bash-mode? %pi-app-bash-mode?-set!)
      ;; Ctrl+O 全局工具输出展开状态（对齐 pi toolOutputExpanded）
      (tools-expanded? pi-app-tools-expanded? %pi-app-tools-expanded?-set!)
      ;; id → bash 卡片的关联表（后台事件回填用）
      (bash-cards %pi-app-bash-cards %pi-app-bash-cards-set!)
      (bash-jobs-chan pi-app-bash-jobs-chan)
      ;; ! 命令的 ESC 中止信号通道：主线程发送，bash worker 流式轮询点探测
      ;; （与 agent 的 abort-chan 分离：chan 消费互斥，共用会抢信号）
      (bash-abort-chan pi-app-bash-abort-chan)
      ;; 测试接缝：注入同步 bash 执行器 (lambda (cmd) (values text exit-code))
      (bash-handler %pi-app-bash-handler)
      ;; ! 命令结果注入会话上下文的回调 (lambda (command text code))；
      ;; 默认投递 (bash_record cmd text code) 任务到 jobs-chan 由后台 worker 落盘
      (record-sink %pi-app-record-sink)
      ;; 模型工具调用 id → 可更新卡片；start/update/end 在同一组件上原地推进
      (tool-cards %pi-app-tool-cards %pi-app-tool-cards-set!)
      (session-name pi-app-session-name %pi-app-session-name-set!)
      ;; /model 会话内切换：当前 provider/model，随下一条消息生效
      (provider pi-app-provider %pi-app-provider-set!)
      (model pi-app-model %pi-app-model-set!)
      ;; 可用模型列表与默认模型（settings），选择器数据源与 · default 标记
      (models pi-app-models %pi-app-models-set!)
      (default-model %pi-app-default-model %pi-app-default-model-set!)
      ;; Ctrl+S 持久化回调 (lambda (provider model-id))
      (on-save-model %pi-app-on-save-model)
      ;; /resume 会话数据源：无参调用返回 (values current-sessions all-thunk)，
      ;; 由 cli.scm 复用 pi-load-resume-sessions 提供；#f 表示不可用
      (resume-sessions pi-app-resume-sessions %pi-app-resume-sessions-set!)
      ;; --no-session 模式：会话持久化已禁用，/resume 明确拒绝切换
      (no-session? pi-app-no-session?)
      ;; 全屏模式的对话记录视口：可滚动，支持 follow 末尾
      (scroll-view pi-app-scroll-view)
      ;; 鼠标滚轮滚动加速器：把滚轮事件换算成滚动行数
      (wheel-accelerator pi-app-wheel-accelerator)
      ;; steering / follow-up 注入通道（主线程写入，后台 worker 轮询消费）
      (steering-chan pi-app-steering-chan)
      (follow-up-chan pi-app-follow-up-chan)
      ;; 待处理消息显示列表（主线程维护，与通道内容 1:1 同步；
      ;; worker 消费时经 user_message 事件逐条移除）
      (steering-pending %pi-app-steering-pending %pi-app-steering-pending-set!)
      (follow-up-pending %pi-app-follow-up-pending %pi-app-follow-up-pending-set!)
      ;; 当前任务的流式 thinking 卡片；结算或下一任务出队时关闭，旧卡片保留
      (thinking-card pi-app-thinking-card %pi-app-thinking-card-set!)
      ;; 当前任务的流式 assistant 正文卡片；块结束、工具开始、结算或出队时关闭，旧卡片保留
      (assistant-card pi-app-assistant-card %pi-app-assistant-card-set!)
      ;; Ctrl+T 思考块全局隐藏标志（对齐上游 hideThinkingBlock）
      (hide-thinking? pi-app-hide-thinking? %pi-app-hide-thinking?-set!)
      ;; 切换后持久化回调 (lambda (hide))，由 cli.scm 接 settings.json 落盘
      (on-save-hide-thinking %pi-app-on-save-hide-thinking)
      ;; 选区状态：包含起始锚点、当前焦点与激活标志（或 #f）
      (selection pi-app-selection %pi-app-selection-set!)
      ;; 瞬态浮层提示（Flash）：包含 (message . expiry-monotonic-millis) 或 #f
      (flash %pi-app-flash %pi-app-flash-set!)
      ;; 会话全局 Token 累计统计
      (tokens pi-app-tokens %pi-app-tokens-set!)
      ;; 最近一次整帧渲染的帧与光标位置 (frame-lines cursor)，供 Working
      ;; 动画轻量 tick 基于上帧仅替换边框行（避免每拍重算全帧布局）；
      ;; #f 表示尚无有效缓存（tick 会回退为整帧渲染）
      (rendered-frame pi-app-rendered-frame %pi-app-rendered-frame-set!)
      ;; 上帧底部 dock 行数（pending + editor + menu + footer）：
      ;; 轻量 tick 据此从帧尾推导 Working 边框行（帧长 - dock 长 + pending 行数）
      (dock-length pi-app-dock-length %pi-app-dock-length-set!)
      ;; 最近一次整帧布局确定的 Working 边框行号（编辑器上边框在帧中的真实下标）；
      ;; busy 时用于轻量 tick 仅刷新该行；idle 或选择器激活时为 #f
      (working-border-row pi-app-working-border-row %pi-app-working-border-row-set!)
      ;; 智能体技能集合与命令启用状态
      (skills pi-app-skills)
      (enable-skill-commands pi-app-enable-skill-commands?)
      ;; 当前渲染帧“跳到最新消息”提示行的屏幕点击热区：(row col width) 或 #f
      (scroll-hint-rect pi-app-scroll-hint-rect %pi-app-scroll-hint-rect-set!)
      ;; 思考等级是否来自用户运行时显式指定（CLI /thinking / Shift+Tab）
      (thinking-level-explicit pi-app-thinking-level-explicit?
        %pi-app-thinking-level-explicit?-set!
      ) ;thinking-level-explicit
      ;; all-in-one 全链故障重试的原地等待状态卡片（#f 表示未在等待）
      (recovery-card pi-app-recovery-card %pi-app-recovery-card-set!)
      ;; 运行中 bash 工具 Elapsed 计时器上次重绘时间戳（#f 表示未在运行/未计时）
      (tool-timer-last-tick pi-app-tool-timer-last-tick
        %pi-app-tool-timer-last-tick-set!
      ) ;tool-timer-last-tick
      ;; 独立于 jobs-chan 的“最新请求选择”通道（latest-wins）：
      ;; /model 与 /thinking 在模型/思考等级计算完成后发布一次完整选择快照
      ;; (provider model-id thinking-level thinking-level-explicit?)；
      ;; Worker 在每次新 Provider 请求前排空并只应用最后一项，从而实现
      ;; 运行中切模立即对下一次请求生效，而不需要额外的串行任务。
      (request-selection-chan pi-app-request-selection-chan)
      ;; /exit 命令请求退出主循环的标志：pi-app-submit! 识别 /exit 后置位，
      ;; 主循环每轮顶部检测到即退出，复用与 Ctrl+D 完全一致的退出清理路径
      (exit-requested pi-app-exit-requested? %pi-app-exit-requested-set!)
      ;; 跨会话 prompt 历史的来源目录（#f 表示不读盘：--no-session 或
      ;; --no-prompt-history）；首次按 Up / ctrl-p 时懒加载，读盘后置位 seeded
      (session-dir pi-app-session-dir)
      (prompt-history-seeded? pi-app-prompt-history-seeded?
        %pi-app-prompt-history-seeded?-set!
      ) ;prompt-history-seeded?
      ;; 退出统计用的当前会话文件路径：--resume/显式 session-file 启动时由
      ;; make-pi-app 设置，/resume 切换后由 session_resumed 事件更新；
      ;; 新建/--continue 启动时为 #f，worker 首次处理消息后惰性创建并回投
      ;; session_file 事件设置。未发消息即退出时保持 #f，不打印退出摘要。
      (session-file pi-app-session-file %pi-app-session-file-set!)
      ;; plan-mode 计划快照：执行中 /plan 回看用，由扩展 widget 事件同步的完整计划行列表
      ;; （#f 表示无可回看）。前台非阻塞阅读直接取此缓存，不向 worker 发请求
      (plan-snapshot %pi-app-plan-snapshot %pi-app-plan-snapshot-set!)
      ;; 暂停重新规划意图：执行回看菜单选择“暂停”后置位，agent_settled 后提交重新规划任务
      (plan-pause-pending? %pi-app-plan-pause-pending?
        %pi-app-plan-pause-pending?-set!
      ) ;plan-pause-pending?
      ;; 规划专用控制通道：生成期间前台发送模式切换与退出指令，lifecycle 在 agent_end 前排空
      (plan-control-chan pi-app-plan-control-chan %pi-app-plan-control-chan-set!)
      ;; Review 专用控制通道：审查/修复期间前台发送 /review 与 /review --auto 的模式切换指令，
      ;; interactive 在每轮审查决策点前排空应用
      (review-control-chan pi-app-review-control-chan
        %pi-app-review-control-chan-set!
      ) ;review-control-chan
      ;; Review 任务活动标志：extension_command 执行期间置位，结算或异常时清除
      (review-active? %pi-app-review-active? %pi-app-review-active?-set!)
      (review-user-mode %pi-app-review-user-mode %pi-app-review-user-mode-set!)
      (review-round %pi-app-review-round %pi-app-review-round-set!)
      (todos-snapshot %pi-app-todos-snapshot %pi-app-todos-snapshot-set!)
      (plan-user-mode %pi-app-plan-user-mode %pi-app-plan-user-mode-set!)
      (pending-bash-count %pi-app-pending-bash-count %pi-app-pending-bash-count-set!)
      (pending-bash-cards %pi-app-pending-bash-cards %pi-app-pending-bash-cards-set!)
      (pending-bash-audit %pi-app-pending-bash-audit %pi-app-pending-bash-audit-set!)
    ) ;define-record-type
    (define %pi-app-term pi-app-term)
    (define pi-app-tool-timer-last-tick-set! %pi-app-tool-timer-last-tick-set!)
    (define (pi-app-selection-set! app sel)
      (%pi-app-selection-set! app sel)
    ) ;define
    (define (pi-app-selection-clear! app)
      (%pi-app-selection-set! app #f)
    ) ;define
    (define (pi-app-selection-active? app)
      (and (pi-app-selection app) (selection-active? (pi-app-selection app)))
    ) ;define

    ;; 瞬态浮层提示（Flash）：包含 (message . expiry-monotonic-millis) 或 #f
    (define* (pi-app-flash! app message (duration-ms 1000))
      (%pi-app-flash-set! app
        (cons message (+ (current-monotonic-millis) duration-ms))
      ) ;%pi-app-flash-set!
    ) ;define*

    (define (pi-app-flash-clear! app)
      (%pi-app-flash-set! app #f)
    ) ;define
    (define (pi-app-flash-message app)
      (let ((f (%pi-app-flash app)))
        (if (and (pair? f) (< (current-monotonic-millis) (cdr f))) (car f) #f)
      ) ;let
    ) ;define
    (define (pi-app-flash-tick! app)
      (let ((f (%pi-app-flash app)))
        (if (and (pair? f) (>= (current-monotonic-millis) (cdr f)))
          (begin
            (%pi-app-flash-set! app #f)
            #t
          ) ;begin
          #f
        ) ;if
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
