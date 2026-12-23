;; pi-code-review-command
;; 将交互命令参数转换为通用 worker 可执行的只读 session 请求。
;;
;; 语法
;; ----
;; (pi-code-review-command args ctx :prepare prepare)
;;
;; 参数
;; ----
;; args : string?
;; `/review` 后的原始参数。
;; ctx : alist?
;; 含 config 的 worker 上下文。
;; prepare : procedure?（可选测试接缝）
;; 接收 parsed 和 config，返回文件收集与 prompt 数据。
;;
;; 返回值
;; ----
;; review-result
;; 参数错误返回 review-error；无变更返回 review-no-files；
;; 成功时返回 review-session-request，含 parsed、config、prompt、on-finish 供通用 worker 执行；
;; 请求 config 的 prepare-request 默认将模型临时切换为 all-in-one/best
;; （未配置 best 时保持原模型），isolate 窗口退出时恢复原模型。
;; 其 run-isolated 窗口进入时先通过 ui 设置 review-mode 状态为 "🔍 review"，
;; 再启用自动审查注入抑制；正常结束或抛异常退出时清除状态并恢复自动审查注入。
;; 进入时状态回调抛异常不会启用注入抑制，也不会执行窗口体。无 UI 宿主时不发送状态更新。
;; /review --auto 的隔离窗口改为按轮递增状态文案 "🔍 review --auto · round n"
;; （从 round 1 起，同轮 fallback 不递增，每次执行重新从 1 开始），其余生命周期与
;; 手动审查一致；手动 /review 仍固定显示 "🔍 review"。未知参数不抛异常，以可读错误结果返回。

(import (liii check)
  (liii string)
  (liii pi code core extensions)
  (gfcode code-review auto)
  (gfcode code-review interactive)
  (gfcode code-review result)
) ;import

(check-set-mode! 'report-failed)

(let* ((seen #f)
       (result
         (pi-code-review-command "--staged --ref=main a.scm"
           (list
             (cons 'config (list (cons 'tools '("bash" "read")) (cons 'provider "google")))
           ) ;list
           :prepare
           (lambda (parsed cfg)
             (set! seen parsed)
             (make-review-session-request #f #f "review" #f #f #f '() '())
           ) ;lambda
         ) ;pi-code-review-command
       ) ;result
      ) ;
  (check (review-session-request? result) => #t)
  (check (review-session-request-prompt result) => "review")
  (check (procedure? (review-session-request-on-finish result)) => #t)
  (check (cdr (assoc 'tools (review-session-request-config result)))
    =>
    '("bash" "read")
  ) ;check
  (check (cdr (assoc 'messages seen)) => '("a.scm"))
  (check (cdr (assoc 'review-ref seen)) => "main")
  (check (cdr (assoc 'staged seen)) => #t)
  (check (cdr (assoc 'code-review seen)) => #t)
  (check (cdr (assoc 'no-skills seen)) => #t)
) ;let*

(check (review-error? (pi-code-review-command "--bad" '())) => #t)

(let ((result (pi-code-review-command ""
                '()
                :prepare (lambda (parsed cfg) (make-review-no-files #f #f))
              ) ;pi-code-review-command
      ) ;result
     ) ;
  (check (review-no-files? result) => #t)
  (check-true (string? (review-no-files-message result)))
) ;let

(let* ((events '())
       (host
         (make-extension-context
           :extra
           (list
             (cons 'ui
               (lambda (key title value)
                 (when (eq? key 'status)
                   (set! events (append events (list (list key title value))))
                 ) ;when
               ) ;lambda
             ) ;cons
           ) ;list
         ) ;make-extension-context
       ) ;host
       (result (pi-code-review-command "a.scm"
                 (list (cons 'extension-context host))
                 :prepare
                 (lambda (parsed cfg) (make-review-session-request #f #f "p" #f #f #f '() '()))
               ) ;pi-code-review-command
       ) ;result
       (isolate (review-session-request-run-isolated result))
      ) ;
  (check (procedure? isolate) => #t)
  (check events => '())
  (isolate
    (lambda ()
      (check (pi-code-review-injection-enabled?) => #f)
      (check events => '((status "review-mode" "🔍 review")))
      'done
    ) ;lambda
  ) ;isolate
  (check (pi-code-review-injection-enabled?) => #t)
  (check (car (reverse events)) => '(status "review-mode" #f))
  (check-catch 'review-status-test
    (isolate (lambda () (error 'review-status-test "boom")))
  ) ;check-catch
  (check (pi-code-review-injection-enabled?) => #t)
  (check (car (reverse events)) => '(status "review-mode" #f))
  (check (length events) => 4)
) ;let*

(let* ((result (pi-code-review-command "a.scm"
                 '()
                 :prepare
                 (lambda (parsed cfg) (make-review-session-request #f #f "p" #f #f #f '() '()))
               ) ;pi-code-review-command
       ) ;result
       (isolate (review-session-request-run-isolated result))
      ) ;
  (check (isolate (lambda () 'ok)) => 'ok)
  (check (pi-code-review-injection-enabled?) => #t)
) ;let*

(let* ((events '())
       (body-ran #f)
       (host
         (make-extension-context
           :extra
           (list
             (cons 'ui
               (lambda (key title value)
                 (when (eq? key 'status)
                   (set! events (append events (list (list key title value))))
                   (when value
                     (error 'review-status-enter-test "ui unavailable")
                   ) ;when
                 ) ;when
               ) ;lambda
             ) ;cons
           ) ;list
         ) ;make-extension-context
       ) ;host
       (result (pi-code-review-command "a.scm"
                 (list (cons 'extension-context host))
                 :prepare
                 (lambda (parsed cfg) (make-review-session-request #f #f "p" #f #f #f '() '()))
               ) ;pi-code-review-command
       ) ;result
       (isolate (review-session-request-run-isolated result))
      ) ;
  (check-catch 'review-status-enter-test
    (isolate (lambda () (set! body-ran #t) 'done))
  ) ;check-catch
  (check body-ran => #f)
  (check (pi-code-review-injection-enabled?) => #t)
  (check events => '((status "review-mode" "🔍 review")))
) ;let*

;; 隔离退出清理：review thunk 抛异常且状态清除回调也抛异常时，
;; 原始审查异常不得被清理的次生失败替换；注入抑制仍必须恢复。
(let* ((events '())
       (host
         (make-extension-context
           :extra
           (list
             (cons 'ui
               (lambda (key title value)
                 (when (eq? key 'status)
                   (set! events (append events (list (list key title value))))
                   (when (not value)
                     (error 'review-status-leave-test "status clear failed")
                   ) ;when
                 ) ;when
               ) ;lambda
             ) ;cons
           ) ;list
         ) ;make-extension-context
       ) ;host
       (result (pi-code-review-command "a.scm"
                 (list (cons 'extension-context host))
                 :prepare
                 (lambda (parsed cfg) (make-review-session-request #f #f "p" #f #f #f '() '()))
               ) ;pi-code-review-command
       ) ;result
       (isolate (review-session-request-run-isolated result))
      ) ;
  (check-catch 'review-thunk-test
    (isolate (lambda () (error 'review-thunk-test "boom")))
  ) ;check-catch
  (check (pi-code-review-injection-enabled?) => #t)
  (check (car (reverse events)) => '(status "review-mode" #f))
) ;let*

;; worker 执行限额透传：ctx 中的 timeout / session-timeout / max-turns
;; 应进入 parsed，供只读审查与可写修复轮次的 run-session-flow 遵守
(let* ((seen #f)
       (result
         (pi-code-review-command "--auto a.scm"
           (list (cons 'config (list (cons 'tools '()) (cons 'provider "google")))
             (cons 'timeout 8)
             (cons 'session-timeout 30)
             (cons 'max-turns 5)
           ) ;list
           :prepare
           (lambda (parsed cfg)
             (set! seen parsed)
             (make-review-session-request parsed #f "review" #f #f #f '() '())
           ) ;lambda
         ) ;pi-code-review-command
       ) ;result
      ) ;
  (check (review-auto-request? result) => #t)
  (check (cdr (assoc 'timeout seen)) => 8)
  (check (cdr (assoc 'session-timeout seen)) => 30)
  (check (cdr (assoc 'max-turns seen)) => 5)
) ;let*

;; 未设置执行限额时 parsed 不得注入这些键，保持 run-session-flow 的缺省回退
(let* ((seen #f)
       (result
         (pi-code-review-command "--auto a.scm"
           (list (cons 'config (list (cons 'tools '()) (cons 'provider "google"))))
           :prepare
           (lambda (parsed cfg)
             (set! seen parsed)
             (make-review-session-request parsed #f "review" #f #f #f '() '())
           ) ;lambda
         ) ;pi-code-review-command
       ) ;result
      ) ;
  (check (assq 'timeout seen) => #f)
  (check (assq 'session-timeout seen) => #f)
  (check (assq 'max-turns seen) => #f)
) ;let*

;; 自动审查隔离窗口：每轮只读审查递增状态栏轮次，从 round 1 开始；
;; 退出（含异常）后清除 review-mode 状态并恢复自动注入。
(let* ((events '())
       (host
         (make-extension-context
           :extra
           (list
             (cons 'ui
               (lambda (key title value)
                 (when (eq? key 'status)
                   (set! events (append events (list (list key title value))))
                 ) ;when
               ) ;lambda
             ) ;cons
           ) ;list
         ) ;make-extension-context
       ) ;host
       (result (pi-code-review-command "--auto a.scm"
                 (list (cons 'extension-context host))
                 :prepare
                 (lambda (parsed cfg)
                   (make-review-session-request parsed #f "p" #f #f #f '() '())
                 ) ;lambda
               ) ;pi-code-review-command
       ) ;result
       (isolate (review-auto-request-isolate result))
      ) ;
  (check (review-auto-request? result) => #t)
  (check (procedure? isolate) => #t)
  (check events => '())
  ;; 第 1 轮只读审查：状态栏显示 round 1
  (isolate (lambda () 'round1))
  (check (pi-code-review-injection-enabled?) => #t)
  (check-true (pair? (member '(status "review-mode"
                                "🔍 review --auto · round 1") events))
  ) ;check-true
  ;; 第 2 轮只读审查：状态栏递增为 round 2
  (isolate (lambda () 'round2))
  (check-true (pair? (member '(status "review-mode"
                                "🔍 review --auto · round 2") events))
  ) ;check-true
  ;; 每轮退出都清除状态
  (check (car (reverse events)) => '(status "review-mode" #f))
) ;let*

;; 自动审查隔离窗口异常退出同样清除 review-mode 状态并恢复自动注入
(let* ((events '())
       (host
         (make-extension-context
           :extra
           (list
             (cons 'ui
               (lambda (key title value)
                 (when (eq? key 'status)
                   (set! events (append events (list (list key title value))))
                 ) ;when
               ) ;lambda
             ) ;cons
           ) ;list
         ) ;make-extension-context
       ) ;host
       (result (pi-code-review-command "--auto a.scm"
                 (list (cons 'extension-context host))
                 :prepare
                 (lambda (parsed cfg)
                   (make-review-session-request parsed #f "p" #f #f #f '() '())
                 ) ;lambda
               ) ;pi-code-review-command
       ) ;result
       (isolate (review-auto-request-isolate result))
      ) ;
  (check-catch 'review-auto-test
    (isolate (lambda () (error 'review-auto-test "boom")))
  ) ;check-catch
  (check (pi-code-review-injection-enabled?) => #t)
  (check-true (pair? (member '(status "review-mode"
                                "🔍 review --auto · round 1") events))
  ) ;check-true
  (check (car (reverse events)) => '(status "review-mode" #f))
) ;let*

;; 手动审查不显示 --auto 与轮次，状态栏固定为 🔍 review
(let* ((events '())
       (host
         (make-extension-context
           :extra
           (list
             (cons 'ui
               (lambda (key title value)
                 (when (eq? key 'status)
                   (set! events (append events (list (list key title value))))
                 ) ;when
               ) ;lambda
             ) ;cons
           ) ;list
         ) ;make-extension-context
       ) ;host
       (result (pi-code-review-command "a.scm"
                 (list (cons 'extension-context host))
                 :prepare
                 (lambda (parsed cfg) (make-review-session-request #f #f "p" #f #f #f '() '()))
               ) ;pi-code-review-command
       ) ;result
       (isolate (review-session-request-run-isolated result))
      ) ;
  (check (review-session-request? result) => #t)
  (isolate (lambda () 'ok))
  (check-true (pair? (member '(status "review-mode" "🔍 review") events)))
  (check-false
    (any
      (lambda (e)
        (and (pair? (cddr e)) (string? (caddr e)) (string-contains? (caddr e) "--auto"))
      ) ;lambda
      events
    ) ;any
  ) ;check-false
) ;let*

;; 状态清除投递失败时有限重试：模拟事件通道瞬时满，状态清除首次返回 #f，
;; 重试后成功，确保 review-mode 文案被清除、不遗留上一轮文案。
(let* ((events '())
       (clear-attempts 0)
       (host
         (make-extension-context
           :extra
           (list
             (cons 'ui
               (lambda (key title value)
                 (when (eq? key 'status)
                   (set! events (append events (list (list key title value))))
                 ) ;when
                 ;; 仅状态清除首次返回 #f（投递失败），重试后返回 #t
                 (if (and (eq? key 'status) (not value))
                   (begin
                     (set! clear-attempts (+ clear-attempts 1))
                     (if (= clear-attempts 1) #f #t)
                   ) ;begin
                   #t
                 ) ;if
               ) ;lambda
             ) ;cons
           ) ;list
         ) ;make-extension-context
       ) ;host
       (result (pi-code-review-command "a.scm"
                 (list (cons 'extension-context host))
                 :prepare
                 (lambda (parsed cfg) (make-review-session-request #f #f "p" #f #f #f '() '()))
               ) ;pi-code-review-command
       ) ;result
       (isolate (review-session-request-run-isolated result))
      ) ;
  (isolate (lambda () 'ok))
  (check clear-attempts => 2)
  (check (car (reverse events)) => '(status "review-mode" #f))
) ;let*

(check-report)
