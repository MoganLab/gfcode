;; %todos-snapshot-widget-title
;; Todo 完整快照使用的隐藏扩展 Widget 名称。
;;
;; 语法
;; ----
;; %todos-snapshot-widget-title
;;
;; 参数
;; ----
;; 常量，无参数。
;;
;; 返回值
;; ----
;; string?，固定为 "todos-snapshot"，同名 Widget 事件只同步快照而不上屏。

(import (scheme base) (liii check) (gfcode app interactive app-todos))
(check-set-mode! 'report-failed)
(check %todos-snapshot-widget-title => "todos-snapshot")

(check-report)
