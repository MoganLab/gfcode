;; saved-model
;; 读取进入规划前的逻辑模型，不包含凭据或请求配置。
;;
;; 语法
;; ----
;; (saved-model s)
;;
;; 参数
;; ----
;; s : plan-state 当前规划状态。
;;
;; 返回值
;; ----
;; (provider . model-id) 字符串对；普通态或无快照时返回 #f。

(set! *load-path* (append '("../ai") *load-path*))
(import (scheme base) (liii check) (liii json) (gfcode plan-mode state))
(check-set-mode! 'report-failed)

(define model '("provider" . "group/A"))

(define plan (toggle-plan initial-state '("read") model))

(define revised (accept-plan (accept-plan plan '("A")) '("B" "C") "Plan"))

(define exec (start-execution revised))

(define progress (mark-progress exec "[DONE:1]" #f))

(define (restore data)
  (let ((entry (list '("type" . "custom") '("customType" . "plan-mode") (cons "data" data))
        ) ;entry
       ) ;
    (restore-state (list entry) '("read") #t '("other" . "B"))
  ) ;let
) ;define

(check (saved-model initial-state) => #f)
(check (saved-model (toggle-plan initial-state '())) => #f)
(check (saved-model (restore-state '() '() #t model)) => model)
(check (saved-model (restore-state '() '() #f model)) => #f)
(for-each
  (lambda (state)
    (check (saved-model state) => model)
    (check (saved-model (restore (snapshot state))) => model)
  ) ;lambda
  (list plan revised exec progress (pause-execution progress))
) ;for-each
(check (json-ref (snapshot progress) "modelBeforePlanMode")
  =>
  '(("provider" . "provider") ("modelId" . "group/A"))
) ;check
(check (saved-model (toggle-plan revised '())) => #f)
(check (assoc "modelBeforePlanMode" (snapshot initial-state)) => #f)
(check
  (saved-model (restore '(("enabled" . true))))
  =>
  #f
) ;check
(for-each
  (lambda (bad)
    (let ((state (restore (list '("executing" . true) (cons "modelBeforePlanMode" bad))))
         ) ;
      (check (executing? state) => #t)
      (check (saved-model state) => #f)
    ) ;let
  ) ;lambda
  '("bad"
    (("provider" . "stub"))
    (("provider" . " ") ("modelId" . "A"))
    (("provider" . "stub") ("modelId" . 42)))
) ;for-each

(check-report)
