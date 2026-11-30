;; pi-session-header-entry-fields
;; 读取会话头的附加字段（包括 Pi 的 parentSession）。
;;
;; 语法
;; ----
;; (pi-session-header-entry-fields header)
;;
;; 参数
;; ----
;; header : 会话头记录。
;;
;; 返回值
;; ----
;; 不属于标准头字段的键值对，新会话默认为空。

(import (liii check) (liii pi code core session-entry header))
(check-set-mode! 'report-failed)

(define fields '(("parentSession" . "parent.jsonl")))
(check (pi-session-header-entry-fields (pi-session-header-entry "id" "ts" "/"))
  =>
  '()
) ;check
(check (pi-session-header-entry-fields (pi-session-header-entry "id" "ts" "/" 3 fields)
       ) ;pi-session-header-entry-fields
  =>
  fields
) ;check

(check-report)
