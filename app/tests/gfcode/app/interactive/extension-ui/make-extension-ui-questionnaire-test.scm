;; make-extension-ui
;; 共享问卷端口：注入端口后暴露 questionnaire 与 has-questionnaire 接口。
;;
;; 语法
;; ----
;; (make-extension-ui events answers questionnaire-port)
;;
;; 参数
;; ----
;; events：事件通道；answers：回答通道；questionnaire-port：问卷端口或 #f。
;;
;; 返回值
;; ----
;; 注入端口后关联表多出 questionnaire 与 has-questionnaire 两项；
;; questionnaire 直接转发题目向量并返回前台原始回答或 #f，
;; has-questionnaire 返回 #t。未注入端口时两项均不存在。
(import (scheme base)
  (liii check)
  (liii go)
  (gfcode app interactive extension-ui)
) ;import
(check-set-mode! 'report-failed)

;; 未注入端口：不暴露问卷接口，能力探测返回 #f
(let* ((events (make-chan 2))
       (answers (make-chan 1))
       (ui (make-extension-ui events answers))
      ) ;
  (check (assq 'questionnaire ui) => #f)
  (check (assq 'has-questionnaire ui) => #f)
) ;let*

;; 注入端口：questionnaire 转发题目并返回前台原始回答
(let* ((events (make-chan 2))
       (answers (make-chan 1))
       (asked #f)
       (port (lambda (qs) (set! asked qs) #(0)))
       (ui (make-extension-ui events answers port))
      ) ;
  (check ((cdr (assq 'has-questionnaire ui))) => #t)
  (let ((q #(fake-question)))
    (check ((cdr (assq 'questionnaire ui)) q) => #(0))
    (check asked => q)
  ) ;let
) ;let*

;; 注入端口：前台取消时端口返回 #f，questionnaire 同样透传 #f
(let* ((events (make-chan 2))
       (answers (make-chan 1))
       (port (lambda (qs) #f))
       (ui (make-extension-ui events answers port))
      ) ;
  (check ((cdr (assq 'questionnaire ui)) #()) => #f)
) ;let*

(check-report)
