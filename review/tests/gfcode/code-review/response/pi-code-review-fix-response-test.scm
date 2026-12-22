;; pi-code-review-fix-response
;; 将正常修复会话的最终消息转换为 review-ok 文本报告或 review-error。
;;
;; 语法
;; ----
;; (pi-code-review-fix-response msgs)
;;
;; 参数
;; ----
;; msgs : list?
;; 会话结束消息列表。
;;
;; 返回值
;; ----
;; review-ok | review-error
;; 正常回复转为文本 review-ok；error、aborted 或截断返回 review-error。

(import (liii check)
  (liii pi ai message)
  (gfcode code-review response)
  (gfcode code-review result)
) ;import

(check-set-mode! 'report-failed)

(let ((r
        (pi-code-review-fix-response
          (list (pi-assistant-message (list (pi-text-block "fixed 1 item")) :stop-reason "stop")
          ) ;list
        ) ;pi-code-review-fix-response
      ) ;r
     ) ;
  (check (review-ok? r) => #t)
  (check (review-ok-report r) => "fixed 1 item")
) ;let

(check
  (review-error? (pi-code-review-fix-response (list (pi-assistant-message '() :stop-reason "error" :error-message "boom"))
                 ) ;pi-code-review-fix-response
  ) ;review-error?
  =>
  #t
) ;check

(check-report)
