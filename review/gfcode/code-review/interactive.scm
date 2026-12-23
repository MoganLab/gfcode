;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode code-review interactive)
  (import (scheme base)
    (liii pi code cli args)
    (liii pi ai config runtime)
    (liii pi code core extensions)
    (gfcode code-review preview)
    (gfcode code-review fix)
    (gfcode code-review fix-todo)
    (gfcode code-review parse)
    (liii pi ai abort)
    (gfcode code-review auto)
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

    (define (%present ctx findings)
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
             (selected (and ui (pi-review-preview findings ui)))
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
    ) ;define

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

    ;; 设置/清除 review-mode 状态。状态更新经 ui 分发到事件通道，
    ;; 可能因通道瞬时满而返回 #f（投递失败）。为避免状态清除丢失、
    ;; 遗留上一轮文案，对 #f 结果做有限次重试；仍失败则原样返回 #f，
    ;; 由调用方区分 UI 不可用与投递失败。非 #f 返回视为成功。
    (define %status-send-retries 3)
    (define (%set-review-status ui text)
      (if (not ui)
        #t
        (let loop
          ((left %status-send-retries))
          (let ((ok (ui 'status "review-mode" text)))
            (if (eq? ok #f) (if (> left 0) (loop (- left 1)) #f) #t)
          ) ;let
        ) ;let
      ) ;if
    ) ;define

    (define (%review-status-text round)
      (string-append "🔍 review --auto · round " (number->string round))
    ) ;define

    ;; 集中化隔离退出清理：先恢复自动注入（必须完成，避免遗留只读叠加层），
    ;; 再清除 review-mode 状态。状态清除失败不得覆盖原始审查异常——
    ;; dynamic-wind 的 after thunk 若抛出会替换 body 抛出的原始异常，
    ;; 因此这里捕获状态清除的次生失败，保证原始审查异常继续传播。
    (define (%isolation-leave ui)
      (pi-code-review-injection-restore!)
      (catch #t (lambda () (%set-review-status ui #f)) (lambda args #f))
    ) ;define

    (define (%run-isolated ctx status-text)
      (let ((ui (%review-ui ctx)))
        (lambda (thunk)
          (dynamic-wind (lambda ()
                          (%set-review-status ui status-text)
                          (pi-code-review-injection-suppress!)
                        ) ;lambda
            (lambda () (pi-review-with-guard-policy thunk))
            (lambda () (%isolation-leave ui))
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
              (lambda () (%isolation-leave ui))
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
              session-file emit report
            ) ;pi-code-review-auto-runner
      (let ((todo-host? (%auto-fix-todo-host? host)))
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
      ) ;let
    ) ;define

    (define (%auto-request parsed config request-config isolate host)
      (make-review-auto-request parsed
        config
        request-config
        isolate
        (lambda (session-file emit report)
          (pi-code-review-auto-runner parsed config request-config isolate host
            session-file emit report
          ) ;pi-code-review-auto-runner
        ) ;lambda
      ) ;make-review-auto-request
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
            (if (review-no-files? request)
              (make-review-no-files %no-files-message #f)
              (let* ((hooks (make-review-model-hooks config ctx))
                     (model-prepare (cdr (assq 'prepare hooks)))
                     (model-isolate (cdr (assq 'isolate hooks)))
                     (request-config (pi-cfg-set config 'prepare-request model-prepare))
                     (mode-isolated (if auto? (%run-auto-isolated ctx) (%run-isolated ctx "🔍 review"))
                     ) ;mode-isolated
                     (isolate
                       (lambda (thunk) (model-isolate (lambda () (mode-isolated thunk))))
                     ) ;isolate
                    ) ;
                (if auto?
                  (%auto-request parsed
                    config
                    request-config
                    isolate
                    (ctx-ref 'extension-context)
                  ) ;%auto-request
                  (make-review-session-request (pi-code-review-parsed parsed)
                    request-config
                    (review-session-request-prompt request)
                    (%on-finish ctx request #f)
                    isolate
                    (review-session-request-notice request)
                    (review-session-request-records request)
                    (review-session-request-paths request)
                  ) ;make-review-session-request
                ) ;if
              ) ;let*
            ) ;if
          ) ;let*
        ) ;if
      ) ;let*
    ) ;define*

  ) ;begin
) ;define-library
