;; planning-tools
;; 从给定工具列表中筛出规划态允许使用的只读工具。
;;
;; 语法
;; ----
;; (planning-tools tools)
;;
;; 参数
;; ----
;; tools : list 工具名字符串列表。
;;
;; 返回值
;; ----
;; list
;; 仅含 read、ls、find、grep、bash、questionnaire、web_search 中原本存在的工具名。

(import (scheme base) (liii check) (gfcode plan-mode rules))
(check-set-mode! 'report-failed)
(check (planning-tools '("edit" "read" "bash" "extra")) => '("read" "bash"))
(check (planning-tools '("questionnaire" "web_search" "write"))
  =>
  '("questionnaire" "web_search")
) ;check
(check (planning-tools '()) => '())

(check-report)
