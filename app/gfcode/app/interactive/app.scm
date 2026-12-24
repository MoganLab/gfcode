;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
(define-library (gfcode app interactive app)
  (export make-pi-app pi-app? pi-app-term pi-app-screen pi-app-editor
    pi-app-queue pi-app-chat pi-app-render! pi-app-submit!
    pi-app-submit-initial! pi-app-drain-queue! pi-app-add-user-message!
    pi-app-add-tool-result! pi-app-add-assistant-text! pi-app-add-retry-message!
    pi-app-jobs-chan pi-app-event-chan pi-app-abort-chan pi-app-poll-events!
    pi-app-plan-control-chan pi-app-working pi-app-working-tick!
    pi-app-review-control-chan %pi-app-review-active?
    %pi-app-review-active?-set! %pi-app-review-user-mode
    %pi-app-review-user-mode-set! %pi-app-review-round %pi-app-review-round-set!
    %pi-app-plan-user-mode %pi-app-plan-user-mode-set! pi-app-thinking-level
    pi-app-supports-thinking? pi-app-cycle-thinking! pi-app-bash-mode?
    pi-app-active-selector pi-app-slash-command-menu pi-app-handle-input!
    pi-app-default-thinking-level pi-app-tools-expanded?
    pi-app-toggle-tool-output! pi-app-bash-jobs-chan pi-app-run-bash!
    pi-app-provider pi-app-model pi-app-models %pi-app-job-payload pi-app-footer
    pi-app-available-thinking-levels pi-app-resume-command?
    pi-app-submit-resume! pi-app-handle-resume-event! pi-app-scroll-view
    pi-app-scroll-up! pi-app-scroll-down! pi-app-scroll-top!
    pi-app-scroll-bottom! pi-app-scroll-line-up! pi-app-scroll-line-down!
    pi-app-frame-lines pi-app-transcript-lines pi-app-wheel-accelerator
    pi-app-handle-mouse! pi-app-handle-mouse-events! pi-app-toggle-thinking!
    pi-app-hide-thinking? pi-app-selection pi-app-selection-set!
    pi-app-selection-clear! pi-app-selection-active? pi-app-tokens
    pi-app-thinking-level-explicit? pi-app-recovery-card pi-app-tool-timer-tick!
    pi-app-has-pending-bash-tool? %tool-timer-frame-interval-ms
  ) ;export
  (import (scheme base)
    (liii pi ai models defaults)
    (scheme file)
    (liii base)
    (liii go)
    (liii time)
    (liii date-time)
    (liii string)
    (liii list)
    (liii os)
    (liii tui)
    (liii pi agent queue)
    (liii pi code core session-stats)
    (liii pi code core context-usage)
    (gfcode app interactive state)
    (gfcode app interactive render)
    (gfcode app interactive thinking)
    (liii pi ai thinking)
    (only (liii pi ai thinking) pi-clamp-thinking-level)
    (gfcode app interactive working)
    (gfcode app interactive worker)
    (gfcode app interactive worker-spawn)
    (gfcode app interactive extension-ui)
    (gfcode app interactive extension-ui-state)
    (liii pi code core extensions render)
    (gfcode question interactive)
    (gfcode app interactive plan-save)
    (gfcode app interactive diff-worker)
    (gfcode app interactive bash)
    (gfcode app interactive app-bash)
    (gfcode app interactive app-tool-timer)
    (gfcode app interactive app-events)
    (gfcode app interactive app-history)
    (gfcode app interactive app-name)
    (gfcode app interactive app-session)
    (gfcode app interactive app-thinking)
    (gfcode app interactive app-model)
    (gfcode app interactive app-resume)
    (gfcode app interactive app-submit)
    (gfcode app interactive app-completion)
    (gfcode app interactive app-prompt-history)
    (gfcode app interactive completion-jobs)
    (gfcode app interactive app-mouse)
    (gfcode app interactive common)
    (gfcode app interactive header)
    (gfcode app interactive footer)
  ) ;import
  (begin
    (register-extension-component-factory!
      (make-extension-component-factory "questionnaire"
        :source "question"
        :make
        (lambda (args done)
          (make-questionnaire-component (if (pair? args) (list->vector (car args)) #())
            done
          ) ;make-questionnaire-component
        ) ;lambda
      ) ;make-extension-component-factory
    ) ;register-extension-component-factory!
    (register-extension-component-factory! (plan-save-extension-factory))
    (define (pi-app-footer app)
      (%pi-app-footer app)
    ) ;define
    (define (pi-app-working-tick! app)
      (let ((q (pi-app-queue app)) (ind (pi-app-working app)))
        (if (not (pi-queue-busy? q))
          (begin
            (working-reset! ind)
            #f
          ) ;begin
          (let ((now (current-monotonic-millis)))
            (cond ((not (working-last-tick ind))
                   ;; busy 首拍：整帧渲染（布局可能变化，需完整重算），从 ⠋ 起始
                   (working-reset! ind)
                   (working-last-tick-set! ind now)
                   (pi-app-render! app)
                   #t
                  ) ;
                  ((>= (- now (working-last-tick ind)) %working-frame-interval-ms)
                   (working-advance! ind)
                   (working-last-tick-set! ind now)
                   ;; 轻量路径：busy 期间布局不变（每拍仅 spinner 帧变化），
                   ;; 基于上帧仅替换 Working 边框行，避免每拍重算整帧
                   ;; （长会话整帧重算成本可达 ~16ms，导致空闲 CPU ~20%）。
                   ;; 回退条件：选择器激活（编辑器行被替换，行定位不适用）
                   ;; 或尚无缓存帧（首次 busy 前未渲染过）
                   (if (%pi-app-render-working-border! app) #t (begin (pi-app-render! app) #t))
                  ) ;
                  (else #f)
            ) ;cond
          ) ;let
        ) ;if
      ) ;let
    ) ;define
    ;; 输入分发：命令菜单激活时处理选择键，其余输入仍交给编辑器；
    ;; thinking 选择器优先，与既有主循环行为一致；
    ;; Windows 使用 alt+q，其他平台使用 alt+enter 排队 follow-up；
    ;; busy 时等运行结束，空闲时等同回车。
    (define* (pi-app-handle-input! app key (is-windows (os-windows?)))
      (let ((selector (pi-app-active-selector app))
            (menu (pi-app-completion-menu app))
            (ed (pi-app-editor app))
           ) ;
        (cond (selector (component-handle-input selector key))
              ((and (eq? key (if is-windows 'alt-q 'alt-enter)) (not menu))
               (let ((text (string-trim (editor-expanded-text ed))))
                 (unless (string-null? text)
                   ;; 与编辑器原生提交同步：入历史 + 清空输入框
                   (history-push! (editor-history ed) text)
                   (editor-set-text! ed "")
                   (pi-app-submit! app text 'follow-up)
                 ) ;unless
                 #t
               ) ;let
              ) ;
              (else
                ;; 首次按 Up / ctrl-p（补全菜单未占用 up）时懒加载磁盘提问：
                ;; 菜单打开时 up 仍归菜单，历史既不灌入也不被翻动
                (when (and (not menu) (memq key '(up ctrl-p)))
                  (pi-app-seed-prompt-history! app)
                ) ;when
                (completion-input! app ed key pi-app-submit!)
              ) ;else
        ) ;cond
      ) ;let
    ) ;define*
    ;; 鼠标事件处理：滚轮上下滚动对话记录；点击派发给 doc 组件树
    ;; （由卡片自身回调完成点击切换展开）；批量入口把连续滚轮合并为一次滚动
    (define (pi-app-handle-mouse! app event)
      (pi-app-handle-mouse-events! app (list event))
    ) ;define
    (define (pi-app-handle-mouse-events! app events)
      (let ((acc (pi-app-wheel-accelerator app))
            (batch-now (current-monotonic-millis))
            (delta 0)
            (handled? #f)
           ) ;
        (for-each
          (lambda (ev)
            ;; 用事件自带的到达时刻而非处理时刻：合并批次内各事件的间隔
            ;; 是滚轮加速的唯一依据，统一取处理时刻会把间隔记为 0 而抹平加速
            ;; （Issue #1382）。无时间戳的旧事件回退到处理时刻，行为不变。
            (let ((now (or (mouse-event-time ev) batch-now)))
              (if (pi-app-handle-scroll-hint-mouse! app ev)
                (set! handled? #t)
                (case (mouse-event-type ev)
                      ((wheel-up)
                       (set! delta (- delta (wheel-scroll-next! acc -1 now)))
                       (set! handled? #t)
                      ) ;
                      ((wheel-down)
                       (set! delta (+ delta (wheel-scroll-next! acc 1 now)))
                       (set! handled? #t)
                      ) ;
                      ((press drag release)
                       (when (pi-app-handle-selection-mouse! app ev)
                         (set! handled? #t)
                       ) ;when
                      ) ;
                      ((click)
                       (when (pi-app-handle-selection-mouse! app ev)
                         (set! handled? #t)
                       ) ;when
                       (when (pi-app-dispatch-mouse! app ev)
                         (set! handled? #t)
                       ) ;when
                      ) ;
                      (else #f)
                ) ;case
              ) ;if
            ) ;let
          ) ;lambda
          events
        ) ;for-each
        (unless (zero? delta)
          (scroll-view-scroll-by! (pi-app-scroll-view app) delta)
        ) ;unless
        handled?
      ) ;let
    ) ;define
    (define (%make-pi-record-sink record-sink jobs-chan)
      (or record-sink
        (lambda (command text code)
          (catch #t
            (lambda ()
              (and (chan-send! jobs-chan (list 'bash_record command text code) 1000) #t)
            ) ;lambda
            (lambda (tag . args)
              (error tag (if (pair? args) (car args) "bash_record send failed"))
            ) ;lambda
          ) ;catch
        ) ;lambda
      ) ;or
    ) ;define
    (define (%make-pi-editor app thinking-level)
      (make-editor ""
        :multiline        #t
        :submit-on-enter? #t
        :top-border       %pi-editor-top-border
        :bottom-border    #t
        :border-color     (pi-thinking-border-color thinking-level)
        :focused          #t
        :on-submit        (lambda (_ txt) (pi-app-submit! app txt))
        :on-change (lambda (ed txt) (%pi-app-editor-on-change app ed txt))
      ) ;make-editor
    ) ;define
    ;; 参数名与调用侧关键字一一对应（:terminal/:handler/:bash-handler/:record-sink 等）
    (define* (make-pi-app (terminal #f)
               (handler #f)
               (bash-handler #f)
               (bash-jobs-chan #f)
               (record-sink #f)
               (provider #f)
               (model #f)
               (thinking-level #f)
               (supports-thinking #t)
               (available-thinking-levels #f)
               (default-thinking-level #f)
               (on-save-thinking-level #f)
               (model-thinking-levels '())
               (session-name #f)
               (models '())
               (default-model #f)
               (on-save-model #f)
               (session-file #f)
               (session-dir #f)
               (resume-sessions #f)
               (no-session? #f)
               (hide-thinking #f)
               (on-save-hide-thinking #f)
               (tokens #f)
               (context-window #f)
               (skills '())
               (enable-skill-commands #t)
               (thinking-level-explicit #f)
               (cwd (getcwd))
               (completion-query #f)
               (completion-jobs (make-completion-jobs))
             ) ;make-pi-app
      (let* ((actual-term (or terminal (make-standard-terminal)))
             ;; 全屏模式：备用屏整帧渲染，内容不随终端滚动
             (screen (make-alt-screen actual-term))
             (header (make-pi-header))
             (chat (make-container))
             (pending-box (make-container))
             (doc (make-container))
             (branch (detect-git-branch))
             (available-levels (or available-thinking-levels '()))
             (tl (and (pair? available-levels)
                   (pi-clamp-thinking-level thinking-level available-levels)
                 ) ;and
             ) ;tl
             (actual-tokens
               (or tokens
                 (if (and session-file (string? session-file) (file-exists? session-file))
                   (pi-session-stats-tokens (pi-get-session-stats session-file))
                   (make-pi-session-token-stats 0 0 0 0)
                 ) ;if
               ) ;or
             ) ;actual-tokens
             (provider (or provider PI_DEFAULT_PROVIDER))
             (model (or model (pi-provider-default-model provider) ""))
             (footer (make-pi-footer
                       :branch            branch
                       :provider          provider
                       :model             model
                       :thinking-level    tl
                       :supports-thinking supports-thinking
                       :session-name      session-name
                       ;; 上下文窗口：页脚左下角上下文占比的容量分母
                       :context-window context-window
                     ) ;make-pi-footer
             ) ;footer
             (queue (make-pi-message-queue))
             (ui-answers (make-chan 1))
             (jobs-chan (make-chan 16))
             (event-chan (make-chan 32))
             (abort-chan (make-chan 1))
             (actual-bash-jobs-chan (or bash-jobs-chan (make-chan 16)))
             (display-jobs (make-chan 16))
             (bash-abort-chan (make-chan 1))
             (steering-chan (make-chan 16))
             (follow-up-chan (make-chan 16))
             ;; 独立于 jobs-chan 的“最新请求选择”通道（latest-wins）：
             ;; /model 与 /thinking 发布完整选择快照，Worker 请求前排空应用最后一项
             (request-selection-chan (make-chan 16))
             (plan-control-chan (make-chan 16))
             (review-control-chan (make-chan 16))
             (actual-record-sink (%make-pi-record-sink record-sink jobs-chan))
             (app (%make-pi-app actual-term
                    screen
                    doc
                    chat
                    pending-box
                    #f
                    #f
                    #f
                    cwd
                    completion-query
                    completion-jobs
                    footer
                    queue
                    handler
                    jobs-chan
                    event-chan
                    abort-chan
                    (make-working-indicator)
                    tl
                    supports-thinking
                    available-levels
                    default-thinking-level
                    on-save-thinking-level
                    model-thinking-levels
                    #f
                    #f
                    '()
                    actual-bash-jobs-chan
                    bash-abort-chan
                    bash-handler
                    actual-record-sink
                    session-name
                    provider
                    model
                    (or models '())
                    default-model
                    on-save-model
                    '()
                    resume-sessions
                    (and no-session? #t)
                    (make-scroll-view doc)
                    (make-wheel-scroll-accelerator)
                    steering-chan
                    follow-up-chan
                    '()
                    '()
                    #f
                    #f
                    (and hide-thinking #t)
                    on-save-hide-thinking
                    #f
                    #f
                    actual-tokens
                    #f
                    #f
                    #f
                    skills
                    (and enable-skill-commands #t)
                    #f
                    (and thinking-level-explicit #t)
                    #f
                    #f
                    request-selection-chan
                    #f
                    display-jobs
                    #f
                    #f
                    (make-extension-ui-state ui-answers)
                    0
                    session-dir
                    #f
                    session-file
                    #f
                    #f
                    plan-control-chan
                    review-control-chan
                    #f
                    #f
                    #f
                    #f
                    #f
                    0
                    #f
                    #f
                  ) ;%make-pi-app
             ) ;app
             (ed (%make-pi-editor app tl))
            ) ;
        (when (> (pi-session-token-stats-total actual-tokens) 0)
          (pi-footer-set-token-stats! footer
            actual-tokens
            #f
            (pi-session-context-usage session-file (pi-footer-context-window footer))
          ) ;pi-footer-set-token-stats!
        ) ;when
        ;; 对话记录（页眉 + 消息卡片）作为可滚动视口内容；
        (container-add! doc header)
        (container-add! doc chat)
        (%pi-app-editor-set! app ed)
        ;; 启动恢复：带 session-file 创建 app 时重建可见历史（只读）
        (pi-app-rebuild-history! app session-file)
        ;; 无自定义 handler 时启动后台 agent worker
        (unless handler
          (%pi-worker-spawn! "display" %pi-display-worker display-jobs event-chan)
          (%pi-worker-spawn! "agent"
            pi-tui-agent-worker
            jobs-chan
            event-chan
            abort-chan
            session-file
            steering-chan
            follow-up-chan
            request-selection-chan
            display-jobs
            ui-answers
            (pi-app-plan-control-chan app)
            (pi-app-review-control-chan app)
          ) ;%pi-worker-spawn!
        ) ;unless
        (unless (or bash-handler bash-jobs-chan)
          (%pi-worker-spawn! "bash" pi-bash-worker actual-bash-jobs-chan
            event-chan bash-abort-chan
          ) ;%pi-worker-spawn!
        ) ;unless
        app
      ) ;let*
    ) ;define*
  ) ;begin
) ;define-library
