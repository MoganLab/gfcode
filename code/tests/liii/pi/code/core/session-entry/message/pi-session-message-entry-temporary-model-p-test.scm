;; pi-session-message-entry-temporary-model?
;; 判断消息是否来自临时模型，恢复时跳过该消息的模型选择，保留实际来源。
;;
;; 语法
;; ----
;; (pi-session-message-entry-temporary-model? entry)
;;
;; 参数
;; ----
;; entry : 会话消息条目。
;;
;; 返回值
;; ----
;; 布尔值，旧条目默认为 #f。
(import (scheme base)
  (liii check)
  (liii pi ai message)
  (liii pi code core session-entry)
) ;import
(check-set-mode! 'report-failed)

(define msg (pi-assistant-message '() :provider "stub" :model "physical"))

(define (roundtrip e)
  (json->pi-session-entry (pi-session-entry->json e))
) ;define
(check (pi-session-message-entry-temporary-model? (roundtrip (pi-session-message-entry "a" #f "ts" msg))
       ) ;pi-session-message-entry-temporary-model?
  =>
  #f
) ;check
(check (pi-session-message-entry-temporary-model? (roundtrip (pi-session-message-entry "b" "a" "ts" msg #t))
       ) ;pi-session-message-entry-temporary-model?
  =>
  #t
) ;check

(check-report)
