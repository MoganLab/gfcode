;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode code-review interactive)
  (import (scheme base)
    (liii go)
    (liii pi code cli args)
    (liii pi ai config runtime)
    (liii pi code core extensions)
    (gfcode code-review preview)
    (gfcode code-review fix)
    (gfcode code-review fix-todo)
    (gfcode code-review parse)
    (liii pi ai abort)
    (gfcode code-review auto)
    (gfcode code-review auto-fix)
    (gfcode code-review args)
    (gfcode code-review policy)
    (gfcode code-review format)
    (gfcode code-review model)
    (gfcode code-review prompt)
    (gfcode code-review modes)
    (gfcode code-review result)
  ) ;import
  (export pi-code-review-command)
  (begin

    (define %no-files-message
      "No changed files found. Specify file paths or make some changes first."
    ) ;define

    (define (%fallback-result ctx request result)
      (let ((runner (cdr (or (assoc 'fallback-runner ctx) '(#f . #f)))))
        (if (procedure? runner)
          (runner (pi-build-fallback-prompt (review-session-request-records request))
            (lambda (msgs) (%interactive-result ctx msgs #f))
          ) ;runner
          result
        ) ;if
      ) ;let
    ) ;define

    (define (%valid-selection? selected)
      (and (list? selected)
        (pair? selected)
        (every
          (lambda (item)
            (and (pair? item)
              (exact-integer? (car item))
              (positive? (car item))
              (pi-review-finding? (cdr item))
            ) ;and
          ) ;lambda
          selected
        ) ;every
      ) ;and
    ) ;define

    ;; target 可选：调用方已排空控制通道时传入该快照，避免重复排空吞掉
    ;; 在切换处理期间入队的 /review --auto 等后续指令。
    (define* (%present ctx findings (target #f))
      (let* ((host (cdr (or (assq 'extension-context ctx) '(host . #f))))
             (extra (if (extension-context? host) (extension-context-extra host) '()))
             (ui
               (and (assq 'ui extra)
                 (procedure? (cdr (assq 'ui extra)))
                 (cdr (assq 'ui extra))
               ) ;and
             ) ;ui
             (send
               (and (assq 'send-user-message! extra)
                 (procedure? (cdr (assq 'send-user-message! extra)))
                 (cdr (assq 'send-user-message! extra))
               ) ;and
             ) ;send
             (target (or target (%drain-review-control (%review-control-chan ctx))))
             (auto-switch? (and (eq? target 'auto) (pair? findings)))
             (picked (if auto-switch? 'auto (and ui (pi-review-preview findings ui))))
             (auto-picked? (or (eq? picked 'auto) (equal? picked '(auto))))
             (selected (if auto-picked? (pi-review-auto-selection findings) picked))
            ) ;
        (when (and send (%valid-selection? selected) (not (pi-aborted?)))
          (catch #t
            (lambda ()
              (let ((prompt (pi-review-fix-prompt selected :progress? #t)))
                (send prompt 'follow-up #t)
                (review-fix-todo 'start host selected)
              ) ;let
            ) ;lambda
            (lambda (tag . args)
              (review-fix-todo 'clear host #f)
              (if (symbol? tag) (apply error tag args) (error 'review-fix-error tag args))
            ) ;lambda
          ) ;catch
        ) ;when
      ) ;let*
    ) ;define*

    (define (%interactive-result ctx msgs auto?)
      (let ((result (pi-code-review-response msgs)))
        (if (and (review-ok? result) (not auto?))
          (make-review-ok (review-ok-findings result) (lambda (fs) (%present ctx fs)))
          result
        ) ;if
      ) ;let
    ) ;define

    (define (%on-finish ctx request auto?)
      (lambda (msgs)
        (let ((result (%interactive-result ctx msgs auto?)))
          (if (and (review-error? result) (not auto?))
            (%fallback-result ctx request result)
            result
          ) ;if
        ) ;let
      ) ;lambda
    ) ;define

    ;; 独立审查会话在抑制窗口内执行：首轮 injector 不消费
    ;; 历史编辑快照；同时开启 guard 只读叠加层（工作区内禁止 edit / write）。
    ;; dynamic-wind 保证异常/中止后两者都恢复。
    (define (%review-ui ctx)
      (let* ((host (cdr (or (assq 'extension-context ctx) '(host . #f))))
             (extra (if (extension-context? host) (extension-context-extra host) '()))
             (ui (assq 'ui extra))
            ) ;
        (and ui (procedure? (cdr ui)) (cdr ui))
      ) ;let*
    ) ;define

    (define (%set-review-status ui text)
      (when ui
        (ui 'status "review-mode" text)
      ) ;when
    ) ;define

    (define (%review-status-text round)
      (string-append "🔍 review --auto · round " (number->string round))
    ) ;define

    (define (%run-isolated ctx status-text)
      (let ((ui (%review-ui ctx)))
        (lambda (thunk)
          (dynamic-wind (lambda ()
                          (%set-review-status ui status-text)
                          (pi-code-review-injection-suppress!)
                        ) ;lambda
            (lambda () (pi-review-with-guard-policy thunk))
            (lambda () (pi-code-review-injection-restore!) (%set-review-status ui #f))
          ) ;dynamic-wind
        ) ;lambda
      ) ;let
    ) ;define

    (define (%run-auto-isolated ctx)
      (let ((ui (%review-ui ctx)) (round 0))
        (lambda (thunk)
          (set! round (+ round 1))
          (let ((status-text (%review-status-text round)))
            (dynamic-wind (lambda ()
                            (%set-review-status ui status-text)
                            (pi-code-review-injection-suppress!)
                          ) ;lambda
              (lambda () (pi-review-with-guard-policy thunk))
              (lambda () (pi-code-review-injection-restore!) (%set-review-status ui #f))
            ) ;dynamic-wind
          ) ;let
        ) ;lambda
      ) ;let
    ) ;define

    (define (%auto-fix-todo-host? host)
      (and (extension-context? host)
        (%review-ui (list (cons 'extension-context host)))
      ) ;and
    ) ;define

    ;; 从扩展上下文取 Review 控制通道（前台 /review 与 /review --auto 写入）
    (define (%review-control-chan ctx-or-host)
      (let* ((host
               (if (extension-context? ctx-or-host)
                 ctx-or-host
                 (let ((p (and (list? ctx-or-host) (assq 'extension-context ctx-or-host))))
                   (and p (cdr p))
                 ) ;let
               ) ;if
             ) ;host
             (extra (if (extension-context? host) (extension-context-extra host) '()))
             (entry (assq 'review-control-chan extra))
            ) ;
        (and entry (cdr entry))
      ) ;let*
    ) ;define

    ;; 排空 Review 控制通道，返回最新请求的目标模式：
    ;; 'auto = 切到 --auto，'manual = 切到手动，'none = 无切换。连续切换以最后为准。
    (define (%drain-review-control chan)
      (let loop
        ((latest 'none))
        (let ((cmd
                (and chan (catch #t (lambda () (chan-try-recv! chan #f)) (lambda args #f)))
              ) ;cmd
             ) ;
          (if (and (pair? cmd) (eq? (car cmd) 'switch))
            (loop (if (cdr cmd) 'auto 'manual))
            latest
          ) ;if
        ) ;let
      ) ;let
    ) ;define

    ;; 运行期切到手动模式：排空控制通道一次，若最终为 (switch . #f) 则把
    ;; 该快照 target 传入 %present 展示预览，避免 %present 重复排空吞掉切换
    ;; 处理期间入队的 /review --auto 等后续指令；返回 'manual 停止自动循环。
    ;; 无切换或切到 auto 返回 #f 继续。
    (define (%maybe-switch-to-manual host findings)
      (let* ((chan (%review-control-chan host)) (target (%drain-review-control chan)))
        (cond
         ((eq? target 'manual)
          (let ((ctx (list (cons 'extension-context host))))
            (%present ctx findings target)
          ) ;let
          'manual
         ) ;
         (else #f)
        ) ;cond
      ) ;let*
    ) ;define

    (define (%auto-fix-emit host emit)
      (if (not (procedure? emit))
        emit
        (lambda (event . args)
          (catch #t
            (lambda ()
              (cond
               ((and (eq? event 'turn_end) (pair? args))
                (review-fix-todo 'turn_end host (list (cons 'message (car args))))
               ) ;
               ((and (eq? event 'agent_end) (pair? args))
                (review-fix-todo 'agent_end host (list (cons 'messages (car args))))
               ) ;
               (else #f)
              ) ;cond
            ) ;lambda
            (lambda rest #f)
          ) ;catch
          (apply emit event args)
        ) ;lambda
      ) ;if
    ) ;define

    (define (%run-auto-fix-with-todo host round selection run-fix)
      (dynamic-wind (lambda () #t)
        (lambda ()
          (review-fix-todo 'start host selection)
          (run-fix round (pi-review-fix-prompt selection :progress? #t))
        ) ;lambda
        (lambda ()
          (if (pi-aborted?)
            (review-fix-todo 'abort host #f)
            (review-fix-todo 'clear host #f)
          ) ;if
        ) ;lambda
      ) ;dynamic-wind
    ) ;define

    (define (pi-code-review-auto-runner parsed config review-cfg isolate host
              session-file emit report model-restore
            ) ;pi-code-review-auto-runner
      (let ((todo-host? (%auto-fix-todo-host? host)))
        (dynamic-wind (lambda () #t)
          (lambda ()
            (run-code-review-auto parsed
              config
              :review-cfg   review-cfg
              :isolate      isolate
              :review-emit  emit
              :fix-emit     (if todo-host? (%auto-fix-emit host emit) emit)
              :session-file session-file
              :run-fix-round
              (and todo-host?
                (lambda (round selection run-fix)
                  (%run-auto-fix-with-todo host round selection run-fix)
                ) ;lambda
              ) ;and
              :decide
              (lambda (round result)
                (and (review-ok? result)
                  (%maybe-switch-to-manual host (review-ok-findings result))
                ) ;and
              ) ;lambda
              :report
              (lambda (kind payload)
                (report kind
                  (if (and (eq? kind 'review) (review-ok? payload))
                    (pi-format-review-findings (review-ok-findings payload))
                    payload
                  ) ;if
                ) ;report
              ) ;lambda
            ) ;run-code-review-auto
          ) ;lambda
          model-restore
        ) ;dynamic-wind
      ) ;let
    ) ;define

    (define (%auto-request parsed config request-config isolate host model-restore)
      (make-review-auto-request parsed
        config
        request-config
        isolate
        (lambda (session-file emit report)
          (pi-code-review-auto-runner parsed config request-config isolate host
            session-file emit report model-restore
          ) ;pi-code-review-auto-runner
        ) ;lambda
      ) ;make-review-auto-request
    ) ;define

    (define (%manual-model-isolate isolate model-restore)
      (lambda (thunk)
        (dynamic-wind (lambda () #t) (lambda () (isolate thunk)) model-restore)
      ) ;lambda
    ) ;define

    (define (%review-model-result parsed auto? config request ctx host)
      (let* ((hooks (make-review-model-hooks config ctx))
             (model-isolate (cdr (assq 'isolate hooks)))
             (model-restore (cdr (assq 'restore hooks)))
             (model-sink (cdr (assq 'sink hooks)))
             (request-config
               (pi-cfg-merge config
                 (list (cons 'prepare-request (cdr (assq 'prepare hooks)))
                   (cons 'model-select-sink model-sink)
                 ) ;list
               ) ;pi-cfg-merge
             ) ;request-config
             (fix-config (pi-cfg-set config 'model-select-sink model-sink))
             (mode-isolated (if auto? (%run-auto-isolated ctx) (%run-isolated ctx "🔍 review"))
             ) ;mode-isolated
             (isolate
               (lambda (thunk) (model-isolate (lambda () (mode-isolated thunk))))
             ) ;isolate
            ) ;
        (if auto?
          (%auto-request parsed fix-config request-config isolate host model-restore)
          (make-review-session-request (pi-code-review-parsed parsed)
            request-config
            (review-session-request-prompt request)
            (%on-finish ctx request #f)
            (%manual-model-isolate isolate model-restore)
            (review-session-request-notice request)
            (review-session-request-records request)
            (review-session-request-paths request)
          ) ;make-review-session-request
        ) ;if
      ) ;let*
    ) ;define

    (define* (pi-code-review-command args ctx (prepare pi-prepare-code-review))
      (define (ctx-ref key)
        (let ((p (assq key ctx)))
          (and p (cdr p))
        ) ;let
      ) ;define
      (define (merge-limits parsed)
        ;; 仅把 worker CLI 设置的执行限额透传进 parsed；#f 表示未设置、
        ;; 保持 run-session-flow 的缺省回退
        (let loop
          ((keys '(timeout session-timeout max-turns)) (res parsed))
          (if (null? keys)
            res
            (let ((v (ctx-ref (car keys))))
              (loop (cdr keys) (if v (cons (cons (car keys) v) res) res))
            ) ;let
          ) ;if
        ) ;let
      ) ;define
      (let* ((options (pi-parse-review-args args))
             (error-message (cdr (assoc 'error options)))
             (config (cdr (or (assoc 'config ctx) '(#f))))
            ) ;
        (if error-message
          (make-review-error error-message)
          (let* ((auto? (cdr (assoc 'auto options)))
                 (worker-no-session (ctx-ref 'no-session))
                 (parsed
                   (merge-limits
                     (list (cons 'messages (cdr (assoc 'files options)))
                       (cons 'review-ref (cdr (assoc 'ref options)))
                       (cons 'staged (cdr (assoc 'staged options)))
                       (cons 'code-review #t)
                       (cons 'no-auto-compact #t)
                       (cons 'no-skills #t)
                       ;; worker --no-session 透传：auto-review 的修复轮次同样禁用持久化
                       (cons 'no-session (or worker-no-session #f))
                     ) ;list
                   ) ;merge-limits
                 ) ;parsed
                 (request (prepare parsed config))
                ) ;
            (if (review-error? request)
              request
              (if (review-no-files? request)
                (make-review-no-files %no-files-message #f)
                (%review-model-result parsed
                  auto?
                  config
                  request
                  ctx
                  (ctx-ref 'extension-context)
                ) ;%review-model-result
              ) ;if
            ) ;if
          ) ;let*
        ) ;if
      ) ;let*
    ) ;define*

  ) ;begin
) ;define-library
