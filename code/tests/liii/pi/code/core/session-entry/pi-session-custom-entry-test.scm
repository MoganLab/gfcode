;; pi-session-custom-entry
;; 构造 Pi v3 扩展状态条目。
;;
;; 语法
;; ----
;; (pi-session-custom-entry id parent-id timestamp custom-type data)
;;
;; 参数
;; ----
;; id、parent-id、timestamp : 会话公共字段。
;; custom-type : 扩展类型字符串。data : JSON 值。
;;
;; 返回值
;; ----
;; 可转换为 JSON 的会话条目；data 不进入模型上下文。

(import (liii check) (liii json) (liii pi code core session-entry))
(check-set-mode! 'report-failed)

(define entry (pi-session-custom-entry "a" #f "ts" "plan" 'null))

(define obj (pi-session-entry->json entry))
(check (json-ref obj "parentId") => 'null)
(check (json-ref obj "type") => "custom")
(check (json-ref obj "customType") => "plan")
(check (json-ref obj "data") => 'null)

(check-report)
