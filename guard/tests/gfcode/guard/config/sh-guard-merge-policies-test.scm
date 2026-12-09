;; sh-guard-merge-policies
;; 按规则 ID 合并两个策略快照。
;;
;; 语法
;; ----
;; (sh-guard-merge-policies base override)
;;
;; 参数
;; ----
;; 参数见语法；路径函数只接收其声明的 cwd 或无参数。
;;
;; 返回值
;; ----
;; any?
;; 返回策略快照或配置路径字符串。
;;
(set! *load-path*
  (append (list "." ".." "../.." "../../.." "../../../.." "../../../../..")
    *load-path*
  ) ;append
) ;set!

(import (scheme base) (liii check) (gfcode guard config) (gfcode guard types))
(check-set-mode! 'report-failed)

(check (sh-guard-policy? (sh-guard-merge-policies (make-sh-guard-policy '() #f)
                           (make-sh-guard-policy '() #f)
                         ) ;sh-guard-merge-policies
       ) ;sh-guard-policy?
  =>
  #t
) ;check

(check-report)
