;; plan-save-decide
;; 规划态决策菜单第 4 项 Save plan.md as:：经 ui 'custom "plan-save" 请求前台另存组件，
;; 组件回调目标路径后退出规划态、不发送执行消息；取消则保持规划态。
;;
;; 语法
;; ----
;; (make-plan-session ctx flag (auto #f))
;;
;; 参数
;; ----
;; ctx : extension-context flag : boolean
;;
;; 返回值
;; ----
;; 选择 Save 并另存成功后恢复全部工具、未发送执行消息并提示保存路径；取消或 extension-ui-cancelled 保持规划态。

(set! *load-path* (append '("../code" "../agent" "../ai") *load-path*))
(import (scheme base)
  (liii check)
  (liii string)
  (only (liii path)
    path
    path->string
    path-join
    path-temp-dir
    path-exists?
    path-mkdir
    path-rmdir
    path-dir?
    path-unlink
  ) ;only
  (liii pi ai message)
  (liii pi code core extensions)
  (gfcode plan-mode lifecycle)
) ;import
(check-set-mode! 'report-failed)

(define sample-plan "Plan:\n1. Inspect file")

;; Save plan.md as:：选择第 4 项，另存组件回调路径后退出规划态，不发送执行消息
(let*-values (((out-dir) (path->string (path-join (path-temp-dir) "gf-plan-save-decide")))
              ((target) (path->string (path-join out-dir "plan.md")))
             ) ;
  (unless (path-exists? (path out-dir))
    (path-mkdir (path out-dir) :parents #t :exist-ok #t)
  ) ;unless
  (let* ((active '("edit" "read" "extra"))
         (sends '())
         (previews 0)
         (questionnaires 0)
         (notice #f)
         (extra
           (list (cons 'branch-entries (lambda () '()))
             (cons 'get-active-tools (lambda () active))
             (cons 'set-active-tools! (lambda (names) (set! active names)))
             (cons 'append-state! (lambda args #t))
             (cons 'send-message!
               (lambda args (set! sends (append sends (list (car args)))))
             ) ;cons
             (cons 'send-user-message! (lambda args #t))
             (cons 'ui
               (lambda (key . args)
                 (case key
                  ((preview) (set! previews (+ previews 1)) #t)
                  ((custom)
                   (cond ((equal? (car args) "questionnaire")
                          (set! questionnaires (+ questionnaires 1))
                          #(3)
                         ) ;
                         ((equal? (car args) "plan-save") target)
                         (else #f)
                   ) ;cond
                  ) ;
                  ((notify) (set! notice (car args)))
                  (else #f)
                 ) ;case
               ) ;lambda
             ) ;cons
           ) ;list
         ) ;extra
         (handler (make-plan-session (make-extension-context :extra extra) #t))
        ) ;
    (handler 'agent_end
      (list
        (cons 'messages
          (list (pi-assistant-message (list (pi-text-block sample-plan))))
        ) ;cons
      ) ;list
    ) ;handler
    (check previews => 1)
    (check questionnaires => 1)
    ;; 另存成功后退出规划态：恢复全部工具，未发送执行消息
    (check-true (equal? active '("edit" "read" "extra")))
    (check sends => '())
    (check-true (string-contains? notice "Plan saved to"))
    (path-unlink target #t)
    (when (path-dir? (path out-dir))
      (path-rmdir out-dir)
    ) ;when
  ) ;let*
) ;let*-values

;; Save 取消（plan-save 回调 #f）：保持规划态，不退出、不执行
(let* ((active '("edit" "read" "extra"))
       (sends '())
       (notice #f)
       (extra
         (list (cons 'branch-entries (lambda () '()))
           (cons 'get-active-tools (lambda () active))
           (cons 'set-active-tools! (lambda (names) (set! active names)))
           (cons 'append-state! (lambda args #t))
           (cons 'send-message!
             (lambda args (set! sends (append sends (list (car args)))))
           ) ;cons
           (cons 'send-user-message! (lambda args #t))
           (cons 'ui
             (lambda (key . args)
               (case key
                ((preview) #t)
                ((custom)
                 (cond ((equal? (car args) "questionnaire") #(3))
                       ((equal? (car args) "plan-save") #f)
                       (else #f)
                 ) ;cond
                ) ;
                ((notify) (set! notice (car args)))
                (else #f)
               ) ;case
             ) ;lambda
           ) ;cons
         ) ;list
       ) ;extra
       (handler (make-plan-session (make-extension-context :extra extra) #t))
      ) ;
  (handler 'agent_end
    (list
      (cons 'messages
        (list (pi-assistant-message (list (pi-text-block sample-plan))))
      ) ;cons
    ) ;list
  ) ;handler
  ;; 取消另存：仍在规划态，工具仍受限
  (check-true (equal? active '("edit" "read")))
  (check sends => '())
) ;let*

;; UI 请求抛出 extension-ui-cancelled 时静默结束，保持规划态
(let* ((active '("edit" "read" "extra"))
       (sends '())
       (extra
         (list (cons 'branch-entries (lambda () '()))
           (cons 'get-active-tools (lambda () active))
           (cons 'set-active-tools! (lambda (names) (set! active names)))
           (cons 'append-state! (lambda args #t))
           (cons 'send-message!
             (lambda args (set! sends (append sends (list (car args)))))
           ) ;cons
           (cons 'send-user-message! (lambda args #t))
           (cons 'ui
             (lambda (key . args)
               (case key
                ((preview custom) (error 'extension-ui-cancelled "cancelled"))
                (else #f)
               ) ;case
             ) ;lambda
           ) ;cons
         ) ;list
       ) ;extra
       (handler (make-plan-session (make-extension-context :extra extra) #t))
      ) ;
  (handler 'agent_end
    (list
      (cons 'messages
        (list (pi-assistant-message (list (pi-text-block sample-plan))))
      ) ;cons
    ) ;list
  ) ;handler
  (check-true (equal? active '("edit" "read")))
  (check sends => '())
) ;let*

(check-report)
