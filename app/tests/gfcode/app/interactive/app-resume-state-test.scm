;; app-resume-state-test
;; 恢复会话状态时按模型映射验证思考档位。
;;
;; 语法
;; ----
;; pi-app-handle-resume-event! app event
;;
;; 参数
;; ----
;; app : pi-app? 应用实例。
;; event : list? 恢复事件，携带会话模型与思考等级。
;;
;; 返回值
;; ----
;; 更新界面会话状态；未映射的等级不能覆盖当前模型的可用档位。

(import (scheme base)
  (liii check)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive app-resume)
) ;import

(check-set-mode! 'report-failed)

(define model
  '((provider . "acme")
    (id . "big")
    (reasoning . #t)
    (thinking-levels "low" "high"))
) ;define

(define app
  (make-pi-app
    :terminal                  (make-virtual-terminal :width 100 :height 40)
    :provider                  "old"
    :model                     "old-model"
    :thinking-level            "low"
    :supports-thinking         #t
    :default-thinking-level    "medium"
    :available-thinking-levels '("low" "high")
    :models                    (list model)
  ) ;make-pi-app
) ;define
(pi-app-handle-resume-event! app
  '(session_resumed "/tmp/a"
     "saved"
     ((thinkingLevel . "high") (model (provider . "acme") (modelId . "big"))))
) ;pi-app-handle-resume-event!
(check (pi-app-thinking-level app) => "high")
(pi-app-handle-resume-event! app
  '(session_resumed "/tmp/b"
     "saved"
     ((thinkingLevel . "max") (model (provider . "acme") (modelId . "big"))))
) ;pi-app-handle-resume-event!
(check (pi-app-thinking-level app) => "high")
(check (pi-app-thinking-level-explicit? app) => #f)


(check-report)
