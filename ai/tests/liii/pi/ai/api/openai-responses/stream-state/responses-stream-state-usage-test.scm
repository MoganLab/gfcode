;; responses-stream-state-usage
;; 读取 OpenAI Responses 流状态中的用量 alist。
;;
;; 语法
;; ----
;; (responses-stream-state-usage state)
;;
;; 参数
;; ----
;; state : responses-stream-state
;; 流状态记录。
;;
;; 返回值
;; ----
;; alist
;; 内部 usage alist，包含 input、output、cacheRead、cacheWrite 与 totalTokens。

(import (liii check) (liii pi ai api openai-responses stream-state))

(check-set-mode! 'report-failed)

(let ((state (make-responses-stream-state)))
  (check (responses-stream-state? state) => #t)
  (check (responses-stream-state-usage state) => '())
) ;let

(let ((state (make-responses-stream-state :usage (list (cons 'input 1)))))
  (check (responses-stream-state-usage state) => (list (cons 'input 1)))
) ;let

(check-report)
