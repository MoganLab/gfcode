;; sh-guard-extra-workspaces
;; 读取当前生效的额外工作区目录列表；默认空，作用域内为绑定的目录列表。
;;
;; 语法
;; ----
;; (sh-guard-extra-workspaces) -> list
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; list
;; 当前绑定的额外工作区目录列表；未绑定时为空列表。

(set! *load-path*
  (append (list "." ".." "../.." "../../.." "../../../.." "../../../../..")
    *load-path*
  ) ;append
) ;set!

(import (scheme base)
  (liii check)
  (gfcode guard workspace)
) ;import
(check-set-mode! 'report-failed)

;; 默认空列表
(check (sh-guard-extra-workspaces) => '())

;; 作用域内返回绑定值，结束后恢复为空
(check
  (sh-guard-with-extra-workspaces '("/a" "/b")
    (lambda () (sh-guard-extra-workspaces))
  ) ;sh-guard-with-extra-workspaces
  =>
  '("/a" "/b")
) ;check
(check (sh-guard-extra-workspaces) => '())

;; 嵌套作用域：内层覆盖外层
(check
  (sh-guard-with-extra-workspaces '("/outer")
    (lambda ()
      (sh-guard-with-extra-workspaces '("/inner")
        (lambda () (sh-guard-extra-workspaces))
      ) ;sh-guard-with-extra-workspaces
    ) ;lambda
  ) ;sh-guard-with-extra-workspaces
  =>
  '("/inner")
) ;check

(check-report)
