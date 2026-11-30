;; current-pi-bash-gfsh
;; 控制是否使用 gfsh 执行 bash 工具命令的参数对象
;;
;; 语法
;; ----
;; (current-pi-bash-gfsh)
;;
;; 参数
;; ----
;; 无
;;
;; 返回值
;; ------
;; boolean?，当前参数对象的布尔值

(import (scheme base) (liii check) (liii pi code core tools bash gfsh))

(check-set-mode! 'report-failed)

;; 默认值为 #f
(check (current-pi-bash-gfsh) => #f)

;; 支持通过 parameterize 动态修改
(parameterize ((current-pi-bash-gfsh #t))
  (check (current-pi-bash-gfsh) => #t)
) ;parameterize

;; 动态作用域退出后恢复为 #f
(check (current-pi-bash-gfsh) => #f)

(check-report)
