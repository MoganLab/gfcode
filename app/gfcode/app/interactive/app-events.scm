;; Copyright (C) 2026 The Goldfish Scheme Authors
;; Licensed under the MIT License
;; 消息卡片、队列调度与后台事件处理
(define-library (gfcode app interactive app-events)
  (export pi-app-chat pi-app-add-user-message! pi-app-add-tool-result!
    pi-app-add-assistant-text! pi-app-add-retry-message! pi-app-drain-queue!
    pi-app-poll-events! %pi-app-job-payload pi-app-queue-steering!
    pi-app-queue-follow-up! pi-app-remove-pending-message!
    pi-app-restore-queues! pi-app-add-status-message!
  ) ;export
  (import (scheme base)
    (scheme write)
    (liii go)
    (liii path)
    (liii string)
    (liii tui)
    (only (liii tui component) component-data)
    (liii pi agent queue)
    (gfcode app interactive state)
    (gfcode app interactive extension-ui)
    (gfcode app interactive render)
    (gfcode app interactive views)
    (only (gfcode app interactive views assistant) %assistant-finalize!)
    (gfcode app interactive working)
    (gfcode app interactive app-bash)
    (gfcode app interactive app-diff)
    (gfcode app interactive app-tool-timer)
    (gfcode app interactive app-markdown)
    (gfcode app interactive app-highlight)
    (gfcode app interactive bash)
    (gfcode app interactive app-name)
    (gfcode app interactive app-queue)
    (gfcode app interactive app-resume)
    (gfcode app interactive app-history)
    (gfcode app interactive app-session)
    (liii pi code core session-stats)
    (liii pi code core context-usage)
    (gfcode app interactive common)
    (gfcode app interactive footer)
    (gfcode app interactive app-recovery)
    (gfcode app interactive app-login)
    (gfcode app interactive app-model)
    (gfcode app interactive review-control)
  ) ;import
  (begin
    ;; add-*! 仅修改容器，由 pi-app-drain-queue! / pi-app-render! 上屏
    (define (pi-app-chat app)
      (container-children (%pi-app-chat app))
    ) ;define
    ;; 对话变化会使滚动行数缓存失效，下一次统计时重新渲染。
    (define (%pi-app-invalidate-scroll! app)
      (scroll-view-invalidate! (pi-app-scroll-view app))
    ) ;define
    (define (pi-app-add-user-message! app text)
      (%pi-app-invalidate-scroll! app)
      (container-add! (%pi-app-chat app) (make-user-card text))
    ) ;define
    (define (pi-app-add-tool-result! app tool-name args status . maybe-result)
      (let ((res (if (pair? maybe-result) (car maybe-result) #f)))
        (%pi-app-invalidate-scroll! app)
        (container-add! (%pi-app-chat app) (make-tool-card tool-name args status res))
      ) ;let
    ) ;define
    (define (pi-app-add-assistant-text! app text)
      (%pi-app-invalidate-scroll! app)
      (let ((card (make-assistant-card text)))
        (container-add! (%pi-app-chat app) card)
        (%markdown-dirty! app card)
      ) ;let
    ) ;define
    (define (pi-app-add-retry-message! app msg)
      (%pi-app-invalidate-scroll! app)
      (container-add! (%pi-app-chat app) (make-retry-card msg))
    ) ;define
    ;; 扩展状态行（对齐上游 ctx.ui.notify -> showStatus）：聊天区 dim 提示，不进输入区
    (define (pi-app-add-status-message! app msg)
      (%pi-app-invalidate-scroll! app)
      (container-add! (%pi-app-chat app) (make-status-card msg))
    ) ;define
    (define (%pi-app-close-thinking-card! app)
      (%pi-app-thinking-card-set! app #f)
    ) ;define
    (define (%pi-app-close-assistant-card! app)
      (let ((card (pi-app-assistant-card app)))
        (when card
          (%assistant-finalize! (component-data card))
          (%markdown-dirty! app card)
        ) ;when
      ) ;let
      (%pi-app-assistant-card-set! app #f)
    ) ;define
    (define (%pi-app-handle-assistant-delta! app delta)
      (when (and (string? delta) (not (string-null? delta)))
        (let ((card (pi-app-assistant-card app)))
          (if card
            (begin
              (%pi-app-invalidate-scroll! app)
              (assistant-card-append-text! card delta)
              (%markdown-dirty! app card)
            ) ;begin
            (let ((new-card (make-assistant-card delta (%markdown-block-display? app))))
              (%pi-app-invalidate-scroll! app)
              (%pi-app-assistant-card-set! app new-card)
              (container-add! (%pi-app-chat app) new-card)
              (%markdown-dirty! app new-card)
            ) ;let
          ) ;if
        ) ;let
      ) ;when
    ) ;define
    (define (%pi-app-handle-thinking-line! app line)
      (%pi-app-invalidate-scroll! app)
      (let ((card (pi-app-thinking-card app)))
        (if card
          (thinking-card-append-line! card line)
          ;; 新建卡片继承 Ctrl+T 当前隐藏状态（对齐上游 hideThinkingBlock 传入构造器）
          (let ((new-card (make-thinking-card line (pi-app-hide-thinking? app))))
            (%pi-app-thinking-card-set! app new-card)
            (container-add! (%pi-app-chat app) new-card)
          ) ;let
        ) ;if
      ) ;let
    ) ;define
    ;; Job 携带初始模型选择；运行中切换由 prepare-request 读取。
    (define (%pi-app-job-payload app msg)
      (list msg
        (pi-app-thinking-level app)
        (pi-app-provider app)
        (pi-app-model app)
        (pi-app-thinking-level-explicit? app)
      ) ;list
    ) ;define
    (define (%dispatch-job! app jobs q msg)
      (chan-try-recv! (pi-app-abort-chan app) #f)
      (if
        (catch #t
          (lambda () (chan-send! jobs (%pi-app-job-payload app msg) 1000))
          (lambda args #f)
        ) ;catch
        #t
        (let ((rest (pi-queue-restore-all! q)))
          (pi-queue-enqueue! q msg)
          (for-each (lambda (m) (pi-queue-enqueue! q m)) rest)
          (pi-queue-finish-task! q)
          (pi-app-flash! app "Failed to dispatch task to worker" 5000)
          (pi-app-add-tool-result! app "worker" '() 'error "Task dispatch failed")
          #f
        ) ;let
      ) ;if
    ) ;define
    ;; 队列调度：消费前先上屏深蓝卡片并即时渲染；返回 #t 表示本次消费并渲染
    (define (pi-app-drain-queue! app)
      (let ((q (pi-app-queue app)) (handler (%pi-app-handler app)))
        (if (not (pi-queue-idle? q))
          #f
          (let loop
            ((rendered #f))
            (let ((msg (pi-queue-dequeue-next! q)))
              (cond ((not msg) rendered)
                    ((and (not handler) (not (%dispatch-job! app (pi-app-jobs-chan app) q msg))) #f)
                    (else (%pi-app-reset-diff! app)
                      (%pi-app-close-thinking-card! app)
                      (%pi-app-close-assistant-card! app)
                      (pi-app-add-user-message! app msg)
                      (working-reset! (pi-app-working app))
                      (pi-app-render! app)
                      (if handler
                        (begin
                          (handler app msg)
                          (pi-queue-finish-task! q)
                          (pi-app-render! app)
                          (loop #t)
                        ) ;begin
                        #t
                      ) ;if
                    ) ;else
              ) ;cond
            ) ;let
          ) ;let
        ) ;if
      ) ;let
    ) ;define
    (define (%pi-app-handle-bash-complete! app ev)
      ;; bash 完成后按 id 回填卡片；未排除结果经 record-sink 注入会话。
      (let* ((id (cadr ev))
             (command (caddr ev))
             (text (cadddr ev))
             (code (list-ref ev 4))
             (excluded? (and (> (length ev) 5) (list-ref ev 5)))
            ) ;
        (let ((entry (assq id (%pi-app-bash-cards app))))
          (when entry
            (bash-card-set-output! (cdr entry) text)
            (bash-card-set-complete! (cdr entry) code)
          ) ;when
        ) ;let
        (%pi-app-record-bash! app command text code excluded?)
      ) ;let*
    ) ;define
    (define (%pi-app-handle-branch-changed! app ev)
      ;; 分支变化优先读取 git-dir 下的 HEAD，否则按 cwd 探测。
      (let* ((git-dir (if (> (length ev) 1) (cadr ev) #f))
             (branch (if (string? git-dir) (git-branch-from-head-file git-dir) (detect-git-branch))
             ) ;branch
            ) ;
        (unless (equal? branch (pi-footer-branch (%pi-app-footer app)))
          (pi-footer-set-branch! (%pi-app-footer app) branch)
        ) ;unless
      ) ;let*
    ) ;define
    (define (%pi-app-find-tool-card app id)
      (let ((entry (assoc id (%pi-app-tool-cards app))))
        (and entry (cdr entry))
      ) ;let
    ) ;define
    (define (%pi-app-handle-tool-start! app ev)
      (let* ((id (cadr ev))
             (name (caddr ev))
             (args (cadddr ev))
             (card (%pi-app-find-tool-card app id))
            ) ;
        (unless card
          (let ((card (make-tool-card name args 'pending)))
            (tool-card-set-expanded! card (pi-app-tools-expanded? app))
            (%pi-app-tool-cards-set! app (cons (cons id card) (%pi-app-tool-cards app)))
            (container-add! (%pi-app-chat app) card)
            (when (tool-card-pending-bash? card)
              (%pi-app-tool-pending-bash-inc! app)
            ) ;when
          ) ;let
        ) ;unless
      ) ;let*
    ) ;define

    (define (%pi-app-handle-tool-update! app ev)
      (let ((card (%pi-app-find-tool-card app (cadr ev))))
        (when card
          (tool-card-set-output! card (car (cddddr ev)))
        ) ;when
      ) ;let
    ) ;define

    (define (%pi-app-handle-tool-end! app ev)
      (if (>= (length ev) 6)
        ;; 新事件：(end id name args is-error? result [duration-ms])
        (let* ((id (cadr ev))
               (name (caddr ev))
               (args (cadddr ev))
               (is-err? (list-ref ev 4))
               (raw-res (list-ref ev 5))
               (duration (and (> (length ev) 6) (list-ref ev 6)))
               (card (%pi-app-find-tool-card app id))
              ) ;
          (unless card
            (set! card (make-tool-card name args 'pending))
            (tool-card-set-expanded! card (pi-app-tools-expanded? app))
            (%pi-app-tool-cards-set! app (cons (cons id card) (%pi-app-tool-cards app)))
            (container-add! (%pi-app-chat app) card)
          ) ;unless
          (when (and card (tool-card-pending-bash? card))
            (%pi-app-tool-pending-bash-dec! app)
          ) ;when
          (tool-card-set-complete! card raw-res is-err? duration)
          (%pi-app-apply-diff! app id card)
        ) ;let*
        ;; 旧自定义 handler：(end name args is-error? result)
        (let ((name (cadr ev))
              (args (caddr ev))
              (is-err? (cadddr ev))
              (raw-res (car (cddddr ev)))
             ) ;
          (pi-app-add-tool-result! app name args (if is-err? 'error 'success) raw-res)
        ) ;let
      ) ;if
    ) ;define

    (define (%pi-app-handle-models-updated! app ev)
      (let-values (((models default-model)
                    (if (and (> (length ev) 1) (cadr ev))
                      (pi-app-model-catalog (cadr ev))
                      (pi-app-model-catalog)
                    ) ;if
                   ) ;
                  ) ;
        (%pi-app-models-set! app models)
        (%pi-app-default-model-set! app default-model)
        (pi-app-refresh-thinking! app
          models
          (and (> (length ev) 2) (caddr ev))
          (and (> (length ev) 3) (eq? (cadddr ev) 'login))
        ) ;pi-app-refresh-thinking!
        (pi-app-render! app)
      ) ;let-values
    ) ;define

    (define (%pi-app-handle-event! app ev)
      (case (car ev)
            ((extension_ui) (apply handle-extension-ui! app (cdr ev)))
            ((extension_custom) (apply handle-extension-custom! app (cdr ev)))
            ((bash_complete) (%pi-app-handle-bash-complete! app ev))
            ((session_name_changed session_name_error) (pi-app-handle-name-event! app ev))
            ((session_stats session_stats_error) (pi-app-handle-session-event! app ev))
            ((session_resumed session_resume_error) (pi-app-handle-resume-event! app ev))
            ;; 记录当前会话路径，供退出统计使用。
            ((session_file) (%pi-app-session-file-set! app (cadr ev)))
            ((session_history_rebuild)
             (unless (pi-app-rebuild-history! app (cadr ev))
               (pi-app-add-tool-result! app
                 "compact"
                 '()
                 'error
                 "Failed to rebuild session history after compaction"
               ) ;pi-app-add-tool-result!
             ) ;unless
            ) ;
            ;; 状态条目落盘失败：仅以警告卡片上屏，不影响已生效的界面状态
            ((session_state_error)
             (pi-app-add-tool-result! app "session" '() 'error (cadr ev))
            ) ;
            ((branch_changed) (%pi-app-handle-branch-changed! app ev))
            ((kimi_oauth_device_code browser_login headless_login
               kimi_oauth_done catalog_ready catalog_reload_failed catalog_done
             ) ;kimi_oauth_device_code
             (%login-event! app ev)
            ) ;
            ((diff_highlight_result) (%pi-app-handle-highlight! app ev))
            ((run_started diff_result turn_diff_summary)
             (%pi-app-handle-diff-event! app ev)
            ) ;
            ((tool_execution_start)
             (%pi-app-close-assistant-card! app)
             (%pi-app-handle-tool-start! app ev)
            ) ;
            ((tool_execution_update) (%pi-app-handle-tool-update! app ev))
            ((tool_execution_end) (%pi-app-handle-tool-end! app ev))
            ((assistant_thinking_line) (%pi-app-handle-thinking-line! app (cadr ev)))
            ((assistant_thinking_end) (%pi-app-close-thinking-card! app))
            ((assistant_text_delta) (%pi-app-handle-assistant-delta! app (cadr ev)))
            ((assistant_text_end) (%pi-app-close-assistant-card! app))
            ((assistant_text)
             (%pi-app-close-assistant-card! app)
             (pi-app-add-assistant-text! app (cadr ev))
            ) ;
            ((message_usage)
             (let* ((usage (cadr ev))
                    (footer (%pi-app-footer app))
                    ;; 事件第三项为当前模型上下文窗口，缺省为 #f。
                    (ev-window (if (> (length ev) 2) (caddr ev) #f))
                    ;; 缺少窗口时回退至页脚记录值。
                    (window (if (and (number? ev-window) (> ev-window 0))
                              ev-window
                              (pi-footer-context-window footer)
                            ) ;if
                    ) ;window
                    (tokens (pi-app-tokens app))
                    (latest-rate (pi-calculate-cache-hit-rate usage))
                    (context-tokens (pi-calculate-context-tokens usage))
                    ;; 全零 usage 沿用当前占比，避免异常闪回 "0.0%"。
                    (context (if (> context-tokens 0)
                               (make-pi-context-usage (pi-context-percent context-tokens window) window #t)
                               #f
                             ) ;if
                    ) ;context
                   ) ;
               (pi-session-token-stats-add-usage! tokens usage)
               (pi-footer-set-token-stats! footer tokens latest-rate context)
             ) ;let*
            ) ;
            ;; 自动压缩后上下文已重建，占比未知（显示 "?"，对齐上游）
            ((compaction) (pi-footer-set-context-unknown! (%pi-app-footer app)))
            ;; all-in-one 交接后刷新页脚当前节点；普通供应商清空为 #f
            ((active_node) (pi-footer-set-active-node! (%pi-app-footer app) (cadr ev)))
            ((recovery_wait recovery_tick recovery_retry recovery_end thinking_clamp)
             (pi-app-handle-status-event! app ev)
            ) ;
            ((retry) (pi-app-add-retry-message! app (cadr ev)))
            ;; 扩展通知（经 event-chan 投递的状态行）：渲染为聊天区 dim 提示
            ((tps_report) (pi-app-add-status-message! app (cadr ev)))
            ((extension_command_notice) (pi-app-add-status-message! app (cadr ev)))
            ((extension_command_error)
             (pi-app-add-tool-result! app "review" '() 'error (cadr ev))
            ) ;
            ((extension_command_report) (pi-app-add-assistant-text! app (cadr ev)))
            ((review_active) (%pi-app-review-active?-set! app (cadr ev)))
            ((model_restored) (pi-app-restore-model! app (cadr ev) (caddr ev)))
            ;; worker 消费了 steering / follow-up 注入消息：
            ;; 移除待处理显示并上屏正式用户卡片（对齐上游 message_start 双动作）
            ((user_message)
             (pi-app-remove-pending-message! app (cadr ev))
             (pi-app-add-user-message! app (cadr ev))
            ) ;
            ;; 重载目录后更新可选模型，登录时同步当前会话的选择。
            ((models_updated) (%pi-app-handle-models-updated! app ev))
            (else #t)
      ) ;case
    ) ;define

    (define (pi-app-poll-events! app)
      (let ((ch (pi-app-event-chan app)) (q (pi-app-queue app)) (has-event #f))
        (define (settle!)
          (when (pi-app-drain-queue! app)
            (set! has-event #f)
          ) ;when
        ) ;define
        (let loop
          ()
          (let ((ev (chan-try-recv! ch #f)))
            (when ev
              (set! has-event #t)
              (case (car ev)
                    ;; aborted 时先显示提示，再解除 busy 锁定。
                    ((agent_settled)
                     (%pi-app-close-thinking-card! app)
                     (%pi-app-close-assistant-card! app)
                     (pi-app-reset-recovery-card! app)
                     (when (and (> (length ev) 1) (cadr ev))
                       (pi-app-add-assistant-text! app "Aborted")
                     ) ;when
                     (pi-queue-finish-task! q)
                     (%pi-app-tool-pending-bash-sync! app)
                     ;; Review 任务结束（正常或中止）：清除活动标志与残留切换指令
                     (pi-app-reset-review-control! app)
                     (%pi-app-settle-diff! app)
                     (settle!)
                    ) ;
                    ((error)
                     (%pi-app-close-thinking-card! app)
                     (%pi-app-close-assistant-card! app)
                     (pi-app-add-tool-result! app "error" '() 'error (cadr ev))
                     (pi-queue-finish-task! q)
                     (%pi-app-tool-pending-bash-sync! app)
                     (pi-app-reset-review-control! app)
                     (settle!)
                    ) ;
                    (else (%pi-app-handle-event! app ev))
              ) ;case
              (loop)
            ) ;when
          ) ;let
        ) ;let
        (%pi-app-pump-highlight! app)
        (when (or (%markdown-pump! app) has-event)
          (pi-app-render! app)
        ) ;when
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
