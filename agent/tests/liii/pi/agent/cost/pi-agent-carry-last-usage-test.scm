;; pi-agent-carry-last-usage
;; 回填响应中缺失或全零的 token usage。
;;
;; 语法
;; ----
;; (pi-agent-carry-last-usage response messages)
;;
;; 参数
;; ----
;; response : assistant message 或 alist。
;; messages : 历史消息列表。
;;
;; 返回值
;; ----
;; assistant message 或 alist。历史中有有效 usage 时回填，否则原样返回。

(import (scheme base) (liii check) (liii pi ai message) (liii pi agent cost))

(check-set-mode! 'report-failed)

(let* ((prior (pi-assistant-message "prior" :usage '((input . 120)
                                                     (output . 18))))
       (response (pi-assistant-message "error"
                   :error-message "request failed"
                   :usage         '((input . 0) (output . 0))
                 ) ;pi-assistant-message
       ) ;response
       (result (pi-agent-carry-last-usage response (list prior)))
      ) ;
  (check-true (pi-assistant-message? result))
  (check (pi-assistant-message-usage result) => '((input . 120) (output . 18)))
  (check (pi-assistant-message-error-message result) => "request failed")
) ;let*

(let* ((response '((role . "assistant")
                   (usage (input . 0) (output . 0))
                   (marker . "preserved"))
       ) ;response
       (history
         '(((role . "assistant") (usage (input . 55) (output . 8))))
       ) ;history
       (result (pi-agent-carry-last-usage response history))
      ) ;
  (check (cdr (assoc 'usage result)) => '((input . 55) (output . 8)))
  (check (cdr (assoc 'marker result)) => "preserved")
) ;let*

(let* ((prior '((role . "assistant") (usage ("input" . 70) ("output" . 9))))
       (response (pi-assistant-message "error" :usage '((input . 0)
                                                        (output . 0))))
       (result (pi-agent-carry-last-usage response (list prior)))
      ) ;
  (check (pi-assistant-message-usage result) => '(("input" . 70) ("output" . 9)))
) ;let*

(check-report)
