;; pi-emit!
;; 依次调用指定事件的扩展监听器，并汇总继续、阻断或输入覆盖结果。
;;
;; 语法
;; ----
;; (pi-emit! target event-type payload) -> alist
;;
;; 参数
;; ----
;; target : extension-registry | extension-api | extension-context
;; 事件所属的扩展对象。
;; event-type : symbol | string
;; 事件名称。
;; payload : any
;; 传给监听器的数据；输入覆盖事件可更新其中的 input/params 字段。
;;
;; 返回值
;; ----
;; alist
;; 通常包含 action 和 payload；监听器可请求 block、terminate 或覆盖输入。
;; 单个监听器抛错会被隔离，后续监听器仍继续执行。
;; extension-ui-cancelled 异常视为静默取消，不向 stderr 输出错误警告。
;;

(import (liii check) (liii pi code core extensions))

(check-set-mode! 'report-failed)


(let ((api (make-extension-api)))
  (check (pi-emit! api 'missing '((input . "old")))
    =>
    '((action . continue) (payload (input . "old")))
  ) ;check
) ;let

(let ((api (make-extension-api)))
  (pi-on! api 'override-input (lambda (payload ctx) (cons 'override "new")))
  (check (pi-emit! api "override-input" '((input . "old") (keep . 1)))
    =>
    '((action . continue) (payload (input . "new") (keep . 1)))
  ) ;check
) ;let

;; 监听器抛出 extension-ui-cancelled 时静默忽略，不向 stderr 打警告，后续监听器继续
(let ((api (make-extension-api))
      (executed #f)
      (err-buf (open-output-string))
      (orig-err *stderr*)
     ) ;
  (pi-on! api
    'cancel-event
    (lambda (payload ctx) (error %extension-ui-cancelled-error-tag "cancelled"))
  ) ;pi-on!
  (pi-on! api
    'cancel-event
    (lambda (payload ctx) (set! executed #t) (cons 'override "ok"))
  ) ;pi-on!
  (dynamic-wind (lambda () (set! *stderr* err-buf))
    (lambda ()
      (check (pi-emit! api "cancel-event" '((input . "old")))
        =>
        '((action . continue) (payload (input . "ok")))
      ) ;check
      (check executed => #t)
      (check (get-output-string err-buf) => "")
    ) ;lambda
    (lambda () (set! *stderr* orig-err))
  ) ;dynamic-wind
) ;let

(check-report)
