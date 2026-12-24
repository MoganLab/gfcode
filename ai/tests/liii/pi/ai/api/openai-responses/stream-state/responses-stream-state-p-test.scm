;; responses-stream-state?
;; 判断对象是否为 OpenAI Responses 流状态记录。
;;
;; 语法
;; ----
;; (responses-stream-state? state)
;;
;; 参数
;; ----
;; state : any
;; 待判断的对象。
;;
;; 返回值
;; ----
;; boolean
;; 是流状态记录返回 #t，否则返回 #f。

(import (liii check) (liii pi ai api openai-responses stream-state))

(check-set-mode! 'report-failed)

(check (responses-stream-state? (make-responses-stream-state)) => #t)

(check (responses-stream-state? '()) => #f)
(check (responses-stream-state? #f) => #f)
(check (responses-stream-state? "state") => #f)
(check (responses-stream-state? 42) => #f)
(check (responses-stream-state? #(1 2 3)) => #f)

(check-report)
