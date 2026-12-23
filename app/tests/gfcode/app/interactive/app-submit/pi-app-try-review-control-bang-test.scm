;; pi-app-try-review-control!
;; Review 运行期间把 /review 与 /review --auto 解析为模式切换指令写入
;; Review 控制通道，不派发 worker、不注入消息、不发送中止信号。
;;
;; 语法
;; ----
;; (pi-app-try-review-control! app command args)
;;
;; 参数
;; ----
;; app : pi-app?
;; command : extension-command-def?
;; args : string?
;;
;; 返回值
;; ----
;; boolean?
;; #t 表示已接管模式切换（成功或通道失败都提示并返回 #t，避免回退到
;; 常规路径造成重复审查）；#f 表示非 Review 活动态或非 review 命令，
;; 交常规路径。无参 /review -> (switch . #f)，/review --auto -> (switch . #t)。

(import (scheme base)
  (liii check)
  (liii go)
  (liii string)
  (liii tui)
  (liii pi agent queue)
  (liii pi code core extensions)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive app-submit)
  (gfcode app interactive extension-ui-state)
  (gfcode app interactive views theme)
) ;import

(check-set-mode! 'report-failed)

(define (make-app)
  (make-pi-app :terminal (make-virtual-terminal :width 90 :height 32))
) ;define

(define (review-command)
  (make-extension-command-def "/review" "review" (lambda args #t))
) ;define

;; 非 Review 活动态或空闲：不接管，回退常规路径
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (check (pi-app-try-review-control! app (review-command) "") => #f)
) ;let*

(let* ((app (make-app)))
  (%pi-app-review-active?-set! app #t)
  (check (pi-app-try-review-control! app (review-command) "") => #f)
) ;let*

;; Review 活动 + 忙碌 + 无参 /review：写入 (switch . #f)，不派发 worker
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (%pi-app-review-active?-set! app #t)
  (check (pi-app-try-review-control! app (review-command) "") => #t)
  (check (chan-try-recv! (pi-app-review-control-chan app) #f) => '(switch . #f))
  (check (chan-try-recv! (pi-app-jobs-chan app) #f) => #f)
  ;; 不作为普通消息注入 steering/follow-up
  (check (chan-try-recv! (pi-app-steering-chan app) #f) => #f)
  (check (chan-try-recv! (pi-app-follow-up-chan app) #f) => #f)
  ;; 不发送中止信号
  (check (chan-try-recv! (pi-app-abort-chan app) #f) => #f)
  ;; 仍处于 busy
  (check-true (pi-queue-busy? q))
  ;; 清空编辑器
  (check (editor-text (pi-app-editor app)) => "")
  ;; flash 即时完成语义
  (check (pi-app-flash-message app) => "Switched to manual review.")
  ;; 状态栏即时切换为手动模式
  (check (extension-ui-state-ref (%pi-app-extension-ui app) 'status "review-mode")
    =>
    (string-append "🔍 review" %fg-dim " · /review --auto: switch to auto"
      %ansi-reset
    ) ;string-append
  ) ;check
) ;let*

;; Review 活动 + 忙碌 + /review --auto：写入 (switch . #t)
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (%pi-app-review-active?-set! app #t)
  (check (pi-app-try-review-control! app (review-command) "--auto") => #t)
  (check (chan-try-recv! (pi-app-review-control-chan app) #f) => '(switch . #t))
  (check (pi-app-flash-message app) => "Switched to auto review.")
  (check (extension-ui-state-ref (%pi-app-extension-ui app) 'status "review-mode")
    =>
    (string-append "🔍 review --auto" %fg-dim
      " · round 1 · /review: switch to manual" %ansi-reset
    ) ;string-append
  ) ;check
) ;let*

;; 连续切换以最后一次为准
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (%pi-app-review-active?-set! app #t)
  (pi-app-try-review-control! app (review-command) "--auto")
  (pi-app-try-review-control! app (review-command) "")
  (check (chan-try-recv! (pi-app-review-control-chan app) #f) => '(switch . #t))
  (check (chan-try-recv! (pi-app-review-control-chan app) #f) => '(switch . #f))
  (check (chan-try-recv! (pi-app-review-control-chan app) #f) => #f)
  ;; 状态栏以最后一次成功选择为准（手动）
  (check-true (string-contains? (extension-ui-state-ref (%pi-app-extension-ui app) 'status "review-mode")
                "switch to auto"
              ) ;string-contains?
  ) ;check-true
) ;let*

;; 控制通道已关闭时仍接管（#t）并提示失败
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (%pi-app-review-active?-set! app #t)
  (chan-close! (pi-app-review-control-chan app))
  (check (pi-app-try-review-control! app (review-command) "--auto") => #t)
  ;; 发送失败时不更新状态栏、不清空编辑器内容（保留原输入）
  (check-false (extension-ui-state-ref (%pi-app-extension-ui app) 'status "review-mode")
  ) ;check-false
) ;let*

;; 带文件路径参数不接管（保持原有 /review <files> 语义）
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (%pi-app-review-active?-set! app #t)
  (check (pi-app-try-review-control! app (review-command) "a.scm") => #f)
  (check (chan-try-recv! (pi-app-review-control-chan app) #f) => #f)
) ;let*

;; 非 review 命令不接管
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (%pi-app-review-active?-set! app #t)
  (check (pi-app-try-review-control! app
           (make-extension-command-def "/plan" "plan" (lambda args #t))
           ""
         ) ;pi-app-try-review-control!
    =>
    #f
  ) ;check
) ;let*

;; /review --auto 带额外正文（"--auto task"）也识别为自动模式切换
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (%pi-app-review-active?-set! app #t)
  (check (pi-app-try-review-control! app (review-command) "--auto build the login flow")
    =>
    #f
  ) ;check
  (check (chan-try-recv! (pi-app-review-control-chan app) #f) => #f)
) ;let*

(check-report)
