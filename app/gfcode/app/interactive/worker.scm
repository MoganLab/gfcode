;; Copyright (C) 2026 The Goldfish Scheme Authors
;; Licensed under the MIT License
(define-library (gfcode app interactive worker)
  ;; worker 线程通过重新 import 库并求值 procedure-source 执行，调用链内部函数须全部导出
  (export make-tui-emit pi-tui-agent-worker pi-tui-run-worker pi-tui-send-event!
    pi-cfg-with-thinking pi-cfg-with-model %worker-job-cfg %cfg-override
    pi-worker-ensure-session-file! pi-worker-handle-job %assistant-error-text
    %poll-one-injected %pi-worker-poll-cfg %worker-cfg-with-session-id
    %job-explicit pi-tui-run-extension-command!
    pi-worker-run-extension-command-job!
  ) ;export
  (import (scheme base)
    (liii pi code config oauth-hook)
    (liii pi code config model-catalog-sync)
    (scheme write)
    (scheme process-context)
    (liii go)
    (liii uuid)
    (liii list)
    (liii string)
    (liii path)
    (liii pi ai abort)
    (liii pi ai log)
    (liii pi ai auth)
    (liii pi ai config credential)
    (liii pi ai config model-metadata)
    (liii pi ai models meta)
    (liii pi ai models route)
    (liii pi code cli args)
    (liii pi code config)
    (liii pi code config user-catalog)
    (only (liii pi code core session-entry) pi-session-state-entry)
    (liii pi code core session-manager)
    (liii pi code core compaction session)
    (liii pi code core compaction flow)
    (liii pi code core session-name)
    (liii pi code core session-stats)
    (liii pi code session-state)
    (liii pi ai retry)
    (liii pi code core extensions runtime)
    (liii pi code core extension-notify)
    (liii pi code core extensions)
    (gfcode app interactive diff-capture)
    (gfcode app interactive worker-emit)
    (gfcode app interactive worker-extension-command)
    (gfcode app interactive extension-ui)
    (gfcode app interactive worker-model)
    (liii pi code modes flow)
    (liii pi code modes output)
    (liii pi code core extensions render)
    (gfcode question interactive)
  ) ;import
  (begin

    (define (%cfg-override cfg pairs)
      (pi-cfg-merge cfg pairs)
    ) ;define

    ;; 轮询一条注入消息：非阻塞拉取并同步回发事件
    (define (%poll-one-injected chan event-chan)
      (let ((msg
              (and chan (catch #t (lambda () (chan-try-recv! chan #f)) (lambda args #f)))
            ) ;msg
           ) ;
        (if (and (string? msg) (not (string-null? msg)))
          (begin
            (pi-tui-send-event! event-chan (list 'user_message msg))
            (list msg)
          ) ;begin
          '()
        ) ;if
      ) ;let
    ) ;define

    ;; worker 运行期 cfg：注入 steering / follow-up 轮询回调，同名键一律替换
    (define (%pi-worker-poll-cfg cfg steering-chan follow-up-chan event-chan)
      (%cfg-override cfg
        (list (cons 'get-steering-messages
                (lambda () (%poll-one-injected steering-chan event-chan))
              ) ;cons
          (cons 'catalog-updated
            (lambda (dir msg . actual)
              (pi-tui-send-event! event-chan
                (list 'catalog_done
                  dir
                  msg
                  (if (pair? actual) (car actual) "gfcode-go-cn")
                  'oauth
                  (uuid4)
                ) ;list
              ) ;pi-tui-send-event!
            ) ;lambda
          ) ;cons
          (cons 'get-follow-up-messages
            (lambda () (%poll-one-injected follow-up-chan event-chan))
          ) ;cons
        ) ;list
      ) ;%cfg-override
    ) ;define

    (define (pi-cfg-with-thinking cfg tl . opt-explicit)
      (pi-cfg-merge cfg
        (cons (cons 'thinking-level tl)
          (if (pair? opt-explicit)
            (list (cons 'thinking-level-explicit? (car opt-explicit)))
            (if (pi-cfg-ref cfg 'thinking-level-explicit?)
              (list (cons 'thinking-level-explicit? #t))
              '()
            ) ;if
          ) ;if
        ) ;cons
      ) ;pi-cfg-merge
    ) ;define

    ;; 覆盖 cfg 的模型相关项（会话内 /model 切换后下一条消息生效，对齐上游 setModel）。
    ;; 1404：委派 worker-model 的共享实现，含 oauth 401 刷新钩子重同步。
    (define (pi-cfg-with-model cfg provider model-id)
      (pi-worker-merge-model cfg provider model-id)
    ) ;define

    (define (%job-explicit job cfg)
      (if (>= (length job) 5)
        (list-ref job 4)
        (pi-cfg-ref cfg 'thinking-level-explicit?)
      ) ;if
    ) ;define

    (define (%worker-job-cfg cfg job . opt-parsed)
      (let* ((base (pi-cfg-with-thinking cfg (cadr job) (%job-explicit job cfg)))
             (model-job? (and (> (length job) 3) (string? (list-ref job 2)) (string? (list-ref job 3)))
             ) ;model-job?
             (provider (and model-job? (list-ref job 2)))
             (old-provider (pi-cfg-ref cfg 'provider))
            ) ;
        (if (not model-job?)
          base
          (let ((cfg* (pi-cfg-with-model base provider (list-ref job 3))))
            (if (equal? provider old-provider)
              cfg*
              (augment-pi-config cfg* (if (pair? opt-parsed) (car opt-parsed) #f))
            ) ;if
          ) ;let
        ) ;if
      ) ;let*
    ) ;define

    (define (%worker-cfg-with-session-id cfg id)
      (if (string? id) (%cfg-override cfg (list (cons 'session-id id))) cfg)
    ) ;define

    ;; /compact 仅作用于 worker 当前绑定的会话。压缩成功后通知主线程重建
    ;; 可见历史，失败时保留磁盘历史并将原因显示为状态卡片。
    (define (%worker-compact-job parsed cfg sfile-box event-chan abort-chan
              eff-box req-sel-chan
            ) ;%worker-compact-job
      (pi-abort-arm-chan! abort-chan #f)
      (let ((sfile (vector-ref sfile-box 0)))
        (define (report! text)
          (pi-tui-send-event! event-chan (list 'tps_report text))
        ) ;define
        (define (settle!)
          (pi-tui-send-event! event-chan (list 'agent_settled #f))
        ) ;define
        (if (not sfile)
          (begin
            (report! "No active session to compact")
            (settle!)
          ) ;begin
          (catch #t
            (lambda ()
              (let* ((base-cfg (if eff-box (pi-effective-cfg-ref eff-box) cfg))
                     (prepare (pi-worker-make-prepare-request (or eff-box (pi-make-effective-cfg-box base-cfg))
                                req-sel-chan
                                parsed
                              ) ;pi-worker-make-prepare-request
                     ) ;prepare
                     (compact-cfg (pi-cfg-merge base-cfg (list (cons 'prepare-request prepare))))
                     (compact-cfg (prepare compact-cfg))
                     (settings (pi-load-compaction-settings (pi-cfg-config-dir compact-cfg)))
                     (timeout (pi-resolve-timeout parsed compact-cfg))
                     (result (pi-compact-session! compact-cfg sfile settings timeout "manual"))
                     (summary (pi-format-compaction-summary result "Compacted"))
                    ) ;
                (pi-tui-send-event! event-chan (list 'session_history_rebuild sfile))
                (pi-tui-send-event! event-chan '(compaction))
                (report! summary)
              ) ;let*
              (settle!)
            ) ;lambda
            (lambda (tag . args)
              (report! (string-append "Compaction failed: " (object->string (cons tag args))))
              (settle!)
            ) ;lambda
          ) ;catch
        ) ;if
      ) ;let
    ) ;define

    ;; 原始堆栈含局部变量和请求内容，只保留 Scheme 文件名和行号。
    (define (%frame-location line)
      (let* ((pos (and (string-starts? line "  ")
                    (not (string-starts? line "   "))
                    (string-position ".scm:" line)
                  ) ;and
             ) ;pos
             (end (and pos (string-position ":" line (+ pos 5))))
             (num
               (and end (string->number (substring line (+ pos 5) end)))
             ) ;num
             (file
               (and (exact-integer? num) (path-name (substring line 2 (+ pos 4))))
             ) ;file
            ) ;
        (and file
          (not (string-contains? file " "))
          (string-append file ":" (number->string num))
        ) ;and
      ) ;let*
    ) ;define

    (define (%log-turn-error! tag)
      (catch #t
        (lambda ()
          (let* ((env (owlet))
                 (file (env 'error-file))
                 (line (env 'error-line))
                 (source (if (and (string? file) (integer? line))
                           (string-append (path-name file) ":" (number->string line))
                           "unknown"
                         ) ;if
                 ) ;source
                 (frames
                   (filter string? (map %frame-location (string-split (stacktrace) "\n")))
                 ) ;frames
                ) ;
            (pi-log-error! (string-append "tui-worker-error stage=turn tag="
                             (if (symbol? tag) (symbol->string tag) "unknown")
                             " source="
                             source
                             " stack="
                             (string-join frames ",")
                           ) ;string-append
            ) ;pi-log-error!
          ) ;let*
        ) ;lambda
        (lambda _ #f)
      ) ;catch
    ) ;define

    (define* (pi-tui-run-worker parsed
               cfg
               user-text
               event-chan
               (session-file #f)
               (window #f)
               (diff #f)
             ) ;pi-tui-run-worker
      (%pi-with-turn-diff diff
        cfg
        (make-tui-emit event-chan (or window (%cfg-context-window cfg)) #t)
        (lambda (run-cfg emit)
          (catch #t
            (lambda ()
              (%worker-assert-cred! run-cfg)
              (run-session-flow parsed
                run-cfg
                user-text
                emit
                (lambda (res-msgs) (emit 'worker_job_finished))
                session-file
                '()
                #f
              ) ;run-session-flow
            ) ;lambda
            (lambda (tag . err-args)
              (let ((text (string-append (object->string tag) ": " (object->string err-args))))
                (%log-turn-error! tag)
                (pi-tui-send-event! event-chan (list 'error text))
              ) ;let
              (pi-tui-send-event! event-chan (list 'agent_settled #f))
            ) ;lambda
          ) ;catch
        ) ;lambda
      ) ;%pi-with-turn-diff
    ) ;define*

    (define (pi-worker-ensure-session-file! parsed cfg sfile-box)
      (unless (vector-ref sfile-box 0)
        (let-values (((sf _sdir) (setup-session-file-with-name parsed cfg (path->string (path-cwd))))
                    ) ;
          (vector-set! sfile-box 0 sf)
        ) ;let-values
      ) ;unless
      (vector-ref sfile-box 0)
    ) ;define

    (define (%worker-reload-cfg cfg job event-chan)
      (let* ((dir
               (if (and (> (length job) 1) (cadr job)) (cadr job) (pi-cfg-config-dir cfg))
             ) ;dir
             (dir-str (if (string? dir) dir (path->string dir)))
             (cur-p (pi-cfg-ref cfg 'provider))
             (new-key (and cur-p (pi-resolve-provider-key cur-p (pi-load-auth dir-str) '() dir-str))
             ) ;new-key
             ;; 重建成功后投递 models_updated，触发 app-events 重建 models/default-model
             (models-store (pi-build-user-catalog dir-str))
            ) ;
        (pi-tui-send-event! event-chan
          (append (list 'models_updated dir-str) (if (pair? (cdr job)) (cddr job) '()))
        ) ;pi-tui-send-event!
        (pi-sync-oauth-refresh-hook
          (%cfg-override
            ;; /login 已更新 auth.json；丢弃旧内存快照后重新初始化。
            (pi-cfg-set cfg 'oauth-store #f)
            (list (cons 'models-store models-store)
              (cons 'settings (pi-load-settings dir))
              (cons 'api-key new-key)
            ) ;list
          ) ;%cfg-override
        ) ;pi-sync-oauth-refresh-hook
      ) ;let*
    ) ;define

    (define (catalog-result dir cfg provider kind . stamp)
      (catch #t
        (lambda ()
          (let ((report (apply %sync-provider! dir cfg provider kind stamp)))
            (if (cdr (assoc 'failed report))
              (values "Model catalog partly updated; retry sync" #f)
              (values "Model catalog synchronized" #t)
            ) ;if
          ) ;let
        ) ;lambda
        (lambda (tag details)
          (values (if (eq? tag 'catalog-error)
                    (car details)
                    "Model catalog update failed; retry sync"
                  ) ;if
            #f
          ) ;values
        ) ;lambda
      ) ;catch
    ) ;define
    (define* (pi-worker-handle-job job
               parsed
               cfg
               sfile-box
               event-chan
               abort-chan
               (steering-chan #f)
               (follow-up-chan #f)
               (eff-box #f)
               (req-sel-chan #f)
               (display-jobs #f)
               (run-id #f)
             ) ;pi-worker-handle-job
      (let* ((trigger? #f)
             (cfg (%pi-worker-poll-cfg cfg steering-chan follow-up-chan event-chan))
             (message? (and (pair? job) (string? (car job))))
             (runtime-job?
               (or message? (and (pair? job) (eq? (car job) 'extension_command)))
             ) ;runtime-job?
             (cfg (if message? (%worker-job-cfg cfg job parsed) cfg))
             (eff-local (or eff-box (pi-make-effective-cfg-box cfg)))
             (cfg (if runtime-job?
                    (pi-cfg-set cfg
                      'prepare-request
                      (pi-worker-make-prepare-request eff-local req-sel-chan parsed)
                    ) ;pi-cfg-set
                    cfg
                  ) ;if
             ) ;cfg
             ;; 预绑定必须带上 add-dirs：guard 等扩展从 ctx extra 读取额外工作区，
             ;; 漏传会让 TUI 会话整体退化为"只有主工作区"。
             (cfg
               (if runtime-job?
                 (begin
                   (when message?
                     (pi-effective-cfg-set! eff-local cfg)
                   ) ;when
                   (bind-extension-runtime cfg
                     (pi-worker-ensure-session-file! parsed cfg sfile-box)
                     (pi-args-ref parsed 'add-dirs '())
                   ) ;bind-extension-runtime
                 ) ;begin
                 cfg
               ) ;if
             ) ;cfg
             (effective-cfg cfg)
            ) ;
        (cond
         ((and (pair? job) (eq? (car job) 'bash_record))
          (catch #t
            (lambda ()
              (append-bash-execution! (pi-worker-ensure-session-file! parsed cfg sfile-box)
                (cadr job)
                (caddr job)
                (cadddr job)
              ) ;append-bash-execution!
            ) ;lambda
            (lambda (tag . args)
              (pi-tui-send-event! event-chan
                (list 'error
                  (string-append "bash record failed: " (object->string (cons tag args)))
                ) ;list
              ) ;pi-tui-send-event!
            ) ;lambda
          ) ;catch
         ) ;
         ((and (pair? job) (eq? (car job) 'session_stats))
          (catch #t
            (lambda ()
              (let* ((sfile (pi-worker-ensure-session-file! parsed cfg sfile-box))
                     (stats (pi-get-session-stats sfile))
                    ) ;
                (pi-tui-send-event! event-chan (list 'session_stats stats))
              ) ;let*
            ) ;lambda
            (lambda (tag . args)
              (pi-tui-send-event! event-chan
                (list 'session_stats_error
                  (string-append "Failed to read session stats: "
                    (object->string (cons tag args))
                  ) ;string-append
                ) ;list
              ) ;pi-tui-send-event!
            ) ;lambda
          ) ;catch
         ) ;
         ((and (pair? job) (eq? (car job) 'session_name))
          (catch #t
            (lambda ()
              (let ((name (pi-normalize-session-name (cadr job))))
                (append-session-info! (pi-worker-ensure-session-file! parsed cfg sfile-box)
                  name
                ) ;append-session-info!
                (pi-tui-send-event! event-chan (list 'session_name_changed name))
              ) ;let
            ) ;lambda
            (lambda (tag . args)
              (pi-tui-send-event! event-chan
                (list 'session_name_error
                  (string-append "Failed to set session name: " (object->string (cons tag args)))
                ) ;list
              ) ;pi-tui-send-event!
            ) ;lambda
          ) ;catch
         ) ;
         ((and (pair? job) (eq? (car job) 'session_state))
          (catch #t
            (lambda ()
              (let* ((file (pi-worker-ensure-session-file! parsed cfg sfile-box))
                     (write-entry (pi-cfg-ref cfg 'extension-write))
                     (type (cadr job))
                     (fields (caddr job))
                    ) ;
                (if (and write-entry (equal? file (pi-cfg-ref cfg 'extension-file)))
                  (write-entry (lambda (id parent ts) (pi-session-state-entry type id parent ts fields))
                  ) ;write-entry
                  (append-session-state-entry! file type fields)
                ) ;if
              ) ;let*
            ) ;lambda
            (lambda (tag . args)
              (pi-tui-send-event! event-chan
                (list 'session_state_error
                  (string-append "Failed to record session state: "
                    (object->string (cons tag args))
                  ) ;string-append
                ) ;list
              ) ;pi-tui-send-event!
            ) ;lambda
          ) ;catch
         ) ;
         ((and (pair? job) (eq? (car job) 'session_resume))
          (catch #t
            (lambda ()
              (let* ((path (cadr job)) (normalized (if (string? path) path (path->string path))))
                (cond ((pi-args-ref parsed 'no-session)
                       (pi-tui-send-event! event-chan
                         (list 'session_resume_error "Session persistence is disabled (--no-session)")
                       ) ;pi-tui-send-event!
                      ) ;
                      ((not (file-exists? normalized))
                       (pi-tui-send-event! event-chan
                         (list 'session_resume_error
                           (string-append "Session file not found: " normalized)
                         ) ;list
                       ) ;pi-tui-send-event!
                      ) ;
                      (else (vector-set! sfile-box 0 normalized)
                        (pi-tui-send-event! event-chan
                          (list 'session_resumed
                            normalized
                            (get-session-name normalized)
                            (pi-session-state-of normalized)
                          ) ;list
                        ) ;pi-tui-send-event!
                      ) ;else
                ) ;cond
              ) ;let*
            ) ;lambda
            (lambda (tag . args)
              (pi-tui-send-event! event-chan
                (list 'session_resume_error
                  (string-append "Failed to resume session: " (object->string (cons tag args)))
                ) ;list
              ) ;pi-tui-send-event!
            ) ;lambda
          ) ;catch
         ) ;
         ((and (pair? job) (eq? (car job) 'compact))
          (%worker-compact-job parsed cfg sfile-box event-chan abort-chan
            eff-box req-sel-chan
          ) ;%worker-compact-job
         ) ;
         ((and (pair? job) (eq? (car job) 'catalog_probe))
          (when (%catalog-ready? (cadr job) (caddr job) (cadddr job))
            (pi-tui-send-event! event-chan (cons 'catalog_ready (cddr job)))
          ) ;when
         ) ;
         ((and (pair? job) (memq (car job) '(catalog_sync login_catalog_sync)))
          (let-values (((msg synced?)
                        (apply catalog-result
                          (cadr job)
                          effective-cfg
                          (caddr job)
                          (cadddr job)
                          (list-tail job 5)
                        ) ;apply
                       ) ;
                      ) ;
            ;; 只有本次登录成功同步的目录可以切换已有模型。
            (pi-tui-send-event! event-chan
              (if (and synced? (eq? (car job) 'login_catalog_sync))
                (list 'catalog_done (cadr job) msg (caddr job) 'login)
                (list 'catalog_done (cadr job) msg (caddr job) (cadddr job) (list-ref job 4))
              ) ;if
            ) ;pi-tui-send-event!
          ) ;let-values
         ) ;
         ((and (pair? job) (eq? (car job) 'reload_models))
          (catch #t
            (lambda () (set! effective-cfg (%worker-reload-cfg cfg job event-chan)))
            (lambda args
              (pi-tui-send-event! event-chan (list 'catalog_reload_failed (cadr job)))
            ) ;lambda
          ) ;catch
          (when eff-box
            (pi-effective-cfg-set! eff-box effective-cfg)
          ) ;when
         ) ;
         ((and (pair? job) (eq? (car job) 'extension_command))
          ;; 同样 arm：否则 ESC 无法中止，残留 aborted 标志还会误结算
          (pi-abort-arm-chan! abort-chan #f)
          ((pi-cfg-ref cfg 'extension-trigger-set!) (lambda () (set! trigger? #t) #t))
          (pi-worker-run-extension-command-job! job
            parsed
            cfg
            sfile-box
            event-chan
            (lambda () (pi-worker-ensure-session-file! parsed cfg sfile-box))
          ) ;pi-worker-run-extension-command-job!
          ((pi-cfg-ref cfg 'extension-trigger-set!) #f)
          (when trigger?
            (pi-tui-run-worker parsed cfg "" event-chan (vector-ref sfile-box 0))
          ) ;when
         ) ;
         (message? (pi-abort-arm-chan! abort-chan #f)
           (let ((window-getter (lambda () (%cfg-context-window (pi-effective-cfg-ref eff-local)))
                 ) ;window-getter
                 (sfile (vector-ref sfile-box 0))
                ) ;
             (when (string? sfile)
               (pi-tui-send-event! event-chan (list 'session_file sfile))
             ) ;when
             (pi-tui-run-worker parsed
               cfg
               (car job)
               event-chan
               sfile
               window-getter
               (and display-jobs (%pi-make-diff-capture run-id display-jobs event-chan))
             ) ;pi-tui-run-worker
           ) ;let
         ) ;message?
         (else (error 'value-error "Invalid worker job"))
        ) ;cond
        effective-cfg
      ) ;let*
    ) ;define*

    (define* (pi-tui-agent-worker jobs-chan
               event-chan
               abort-chan
               (initial-session-file #f)
               (steering-chan #f)
               (follow-up-chan #f)
               (request-selection-chan #f)
               (display-jobs #f)
               (ui-answers #f)
               (plan-control-chan #f)
             ) ;pi-tui-agent-worker
      (default-extension-registry)
      (let* ((parsed (parse-pi-args (cdr (command-line))))
             (extension-ui (make-extension-ui event-chan ui-answers))
             (custom-dispatch (cdr (assq 'custom extension-ui)))
             (questionnaire-factory
               (make-extension-component-factory "questionnaire"
                 :source "question"
                 :make
                 (lambda (args done)
                   (make-questionnaire-component (if (pair? args) (list->vector (car args)) #())
                     done
                   ) ;make-questionnaire-component
                 ) ;lambda
               ) ;make-extension-component-factory
             ) ;questionnaire-factory
             (register-extension-component-factory! questionnaire-factory)
             (cfg (augment-pi-config (resolve-pi-config parsed (get-environment-variables) :tui? #t)
                    parsed
                  ) ;augment-pi-config
             ) ;cfg
             (cfg (if ui-answers (pi-cfg-set cfg 'extension-ui extension-ui) cfg))
             (cfg (pi-cfg-set cfg 'custom-ui custom-dispatch))
             (cfg (if plan-control-chan (pi-cfg-set cfg 'plan-control-chan plan-control-chan) cfg)
             ) ;cfg
             (sfile-box (vector initial-session-file))
             (eff-box (pi-make-effective-cfg-box cfg))
            ) ;
        ;; 用可换行的消息卡片提示恢复方式，不结算任务，继续接收同步和切换操作。
        (let ((missing (pi-cfg-ref cfg 'missing-default-model)))
          (when missing
            (pi-tui-send-event! event-chan
              (list 'assistant_text
                (%model-unavailable-message (pi-cfg-ref cfg 'provider) missing)
              ) ;list
            ) ;pi-tui-send-event!
          ) ;when
        ) ;let
        (set-pi-retry-logger! (lambda (msg) (pi-tui-send-event! event-chan (list 'retry msg)))
        ) ;set-pi-retry-logger!
        ;; arm 扩展通知：worker 会话内生效（go 起独立 s7 会话），扩展经 ctx.ui.notify
        ;; 输出提示行由此投递回主线程渲染为聊天区状态行（同属会话级注入模式）
        (pi-extension-notify-set! (lambda (msg) (pi-tui-send-event! event-chan (list 'tps_report msg)) #t)
        ) ;pi-extension-notify-set!
        ;; 新建 TUI 会话在首条消息前先绑定扩展运行时并触发 session_start，
        ;; 让 plan-mode 等扩展能在启动期就推送状态栏（如 📝 autoplan）。bind
        ;; 内部会 emit session_start，因此无需再单独 emit。恢复会话由主线程
        ;; 已持有 session-file，首轮消息时会绑定并触发，此处仅新建会话补充。
        (unless (or initial-session-file
                  (pi-args-ref parsed 'continue)
                  (pi-args-ref parsed 'resume)
                  (pi-args-ref parsed 'session-file)
                ) ;or
          (catch #t
            (lambda ()
              (let ((startup-cfg (pi-cfg-set cfg
                                   'prepare-request
                                   (pi-worker-make-prepare-request eff-box request-selection-chan parsed)
                                 ) ;pi-cfg-set
                    ) ;startup-cfg
                   ) ;
                (set! cfg
                  (bind-extension-runtime startup-cfg
                    (pi-worker-ensure-session-file! parsed startup-cfg sfile-box)
                    (pi-args-ref parsed 'add-dirs '())
                  ) ;bind-extension-runtime
                ) ;set!
              ) ;let
            ) ;lambda
            (lambda args #f)
          ) ;catch
        ) ;unless
        (let loop
          ((current-cfg (%worker-cfg-with-session-id cfg (uuid7))) (run-id 1))
          (let ((job (chan-recv! jobs-chan)))
            (when (and job (not (eof-object? job)))
              ;; job 级异常边界：cfg 派生、会话文件创建、扩展运行时绑定都在
              ;; pi-tui-run-worker 的 catch 之外执行，抛错会直接终止 worker
              ;; goroutine，TUI 收不到 error / agent_settled 而永久卡在运行态。
              ;; 这里兜底回投错误并沿用上一份 cfg 继续接收后续 job。
              (loop
                (catch #t
                  (lambda ()
                    (pi-worker-handle-job job parsed current-cfg sfile-box
                      event-chan abort-chan steering-chan follow-up-chan eff-box
                      request-selection-chan display-jobs run-id
                    ) ;pi-worker-handle-job
                  ) ;lambda
                  (lambda (tag . err-args)
                    (pi-tui-send-event! event-chan
                      (list 'error
                        (string-append (object->string tag) ": " (object->string err-args))
                      ) ;list
                    ) ;pi-tui-send-event!
                    (pi-tui-send-event! event-chan (list 'agent_settled #f))
                    current-cfg
                  ) ;lambda
                ) ;catch
                (+ run-id 1)
              ) ;loop
            ) ;when
          ) ;let
        ) ;let
      ) ;let*
    ) ;define*
  ) ;begin
) ;define-library
