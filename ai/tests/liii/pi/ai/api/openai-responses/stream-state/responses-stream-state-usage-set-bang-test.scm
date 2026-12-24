;; responses-stream-state-usage-set!
;; 设置 OpenAI Responses 流状态中的用量 alist。
;;
;; 语法
;; ----
;; (responses-stream-state-usage-set! state value)
;;
;; 参数
;; ----
;; state : responses-stream-state
;; value : alist
;; 流状态记录。
;;
;; 返回值
;; ----
;; alist
;; 内部 usage alist，包含 input、output、cacheRead、cacheWrite 与 totalTokens。

(import (liii check) (liii pi ai api openai-responses stream-state))

(check-set-mode! 'report-failed)

(let ((state (make-responses-stream-state)))
  (responses-stream-state-usage-set! state (list (cons 'input 1)))
  (check (responses-stream-state-usage state) => (list (cons 'input 1)))
  (responses-stream-state-usage-set! state (list (cons 'input 9)))
  (check (responses-stream-state-usage state) => (list (cons 'input 9)))
) ;let

(check-report)
