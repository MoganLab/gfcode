;; planning-tools
;; 从给定工具列表中筛出规划态允许使用的工具。
;;
;; 语法
;; ----
;; (planning-tools tools (auto? #f))
;;
;; 参数
;; ----
;; tools : list 工具名字符串列表。
;; auto? : boolean 是否处于自动规划模式，默认 #f。为真时排除 questionnaire。
;;
;; 返回值
;; ----
;; list
;; 保留 read、edit、write、ls、find、grep、bash、web_search 中原本存在的工具名；
;; 非 auto 模式还含 questionnaire。实际写入路径由 guard 临时叠加层限制在系统临时目录。

(import (scheme base) (liii check) (gfcode plan-mode rules))
(check-set-mode! 'report-failed)
(check (planning-tools '("edit" "read" "bash" "extra"))
  =>
  '("edit" "read" "bash")
) ;check
(check (planning-tools '("questionnaire" "web_search" "write"))
  =>
  '("questionnaire" "web_search" "write")
) ;check
(check (planning-tools '()) => '())

;; 自动模式：排除 questionnaire，保留只读调查工具与临时目录写入工具
(check (planning-tools '("edit" "read" "bash" "questionnaire" "web_search") #t)
  =>
  '("edit" "read" "bash" "web_search")
) ;check
(check (planning-tools '("questionnaire" "write" "read") #t)
  =>
  '("write" "read")
) ;check
(check (planning-tools '() #t) => '())

(check-report)
