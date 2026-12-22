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
    (liii pi ai abort)
    (gfcode code-review auto)
    (gfcode code-review args)
    (gfcode code-review policy)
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

    ;; 结构化审查失败时降级为只读 fallback 提示词重试一次；
    ;; fallback 也不可用（worker 无此字段）时回退原结果。
    (define (%fallback-result ctx request result)
      (let ((runner (cdr (or (assoc 'fallback-runner ctx) '(#f . #f)))))
        (if (procedure? runner)
          ;; 降级会话保持只读；提示词由 fallback 构造器生成，
          ;; 结算仍用统一响应解析（不再重试）
          (runner (pi-build-fallback-prompt (review-session-request-records request))
            (lambda (msgs) (%interactive-result ctx msgs))
          ) ;runner
          result
        ) ;if
      ) ;let
    ) ;define

    (define (%present ctx findings)
      (let* ((host (cdr (or (assq 'extension-context ctx) '(host . #f))))
             (extra (if (extension-context? host) (extension-context-extra host) '()))
             (ui (assq 'ui extra))
             (send (assq 'send-user-message! extra))
             (selected (and ui (pi-review-preview findings (cdr ui))))
            ) ;
        (when (and send (pair? selected) (not (pi-aborted?)))
          ((cdr send) (pi-review-fix-prompt selected) 'follow-up #t)
        ) ;when
      ) ;let*
    ) ;define

    (define (%interactive-result ctx msgs)
      (let ((result (pi-code-review-response msgs)))
        (if (review-ok? result)
          (make-review-ok (review-ok-findings result) (lambda (fs) (%present ctx fs)))
          result
        ) ;if
      ) ;let
    ) ;define

    (define (%on-finish ctx request)
      (lambda (msgs)
        (let ((result (%interactive-result ctx msgs)))
          (if (review-error? result) (%fallback-result ctx request result) result)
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

    (define (%run-isolated ctx)
      (let ((ui (%review-ui ctx)))
        (lambda (thunk)
          (dynamic-wind (lambda ()
                          (pi-code-review-injection-suppress!)
                          (%set-review-status ui "🔍 review")
                        ) ;lambda
            (lambda () (pi-review-with-guard-policy thunk))
            (lambda () (pi-code-review-injection-restore!) (%set-review-status ui #f))
          ) ;dynamic-wind
        ) ;lambda
      ) ;let
    ) ;define

    (define* (pi-code-review-command args ctx (prepare pi-prepare-code-review))
      (let* ((options (pi-parse-review-args args))
             (error-message (cdr (assoc 'error options)))
             (config (cdr (or (assoc 'config ctx) '(#f))))
            ) ;
        (if error-message
          (make-review-error error-message)
          (let* ((parsed
                   (list (cons 'messages (cdr (assoc 'files options)))
                     (cons 'review-ref (cdr (assoc 'ref options)))
                     (cons 'staged (cdr (assoc 'staged options)))
                     (cons 'code-review #t)
                     (cons 'no-auto-compact #t)
                     (cons 'no-skills #t)
                   ) ;list
                 ) ;parsed
                 (request (prepare parsed config))
                ) ;
            (if (review-no-files? request)
              (make-review-no-files %no-files-message #f)
              (let* ((hooks (make-review-model-hooks config ctx))
                     (model-prepare (cdr (assq 'prepare hooks)))
                     (model-isolate (cdr (assq 'isolate hooks)))
                     (request-config (pi-cfg-set config 'prepare-request model-prepare))
                    ) ;
                (make-review-session-request (pi-code-review-parsed parsed)
                  request-config
                  (review-session-request-prompt request)
                  (%on-finish ctx request)
                  (lambda (thunk) (model-isolate (lambda () ((%run-isolated ctx) thunk))))
                  (review-session-request-notice request)
                  (review-session-request-records request)
                  (review-session-request-paths request)
                ) ;make-review-session-request
              ) ;let*
            ) ;if
          ) ;let*
        ) ;if
      ) ;let*
    ) ;define*

  ) ;begin
) ;define-library
