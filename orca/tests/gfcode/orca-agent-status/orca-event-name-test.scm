;; orca-event-name
;; 把 gfcode 会话生命周期事件符号映射为 Orca hook 事件名字符串。仅已知事件
;; 映射为同名，未知事件返回 #f。
;;
;; 语法
;; ----
;; (orca-event-name event-sym)
;;
;; 参数
;; ----
;; event-sym : (or symbol? string?)
;; 生命周期事件符号或字符串。
;;
;; 返回值
;; ----
;; (or #f string?)
;; 已知事件返回其名字字符串，未知返回 #f。

(import (scheme base) (liii check) (gfcode orca-agent-status))

(check-set-mode! 'report-failed)

;; 1. 已知事件映射为同名 hook 事件名
(check (orca-event-name 'session_start) => "session_start")
(check (orca-event-name 'before_agent_start) => "before_agent_start")
(check (orca-event-name 'agent_start) => "agent_start")
(check (orca-event-name 'agent_end) => "agent_end")
(check (orca-event-name 'agent_settled) => "agent_settled")

;; 2. 字符串入参同样映射
(check (orca-event-name "agent_start") => "agent_start")

;; 3. 未知事件返回 #f
(check (orca-event-name 'unknown_event) => #f)
(check (orca-event-name "not_a_hook_event") => #f)

(check-report)
