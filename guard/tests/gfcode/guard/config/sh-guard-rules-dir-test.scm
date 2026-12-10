;; sh-guard-rules-dir
;; 返回内置规则库目录路径（resources/rules），供 rule-id 字符串引用加载。
;;
;; 语法
;; ----
;; (sh-guard-rules-dir)
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; string?
;; 返回内置规则库目录的绝对路径，以 resources/rules 结尾。

(set! *load-path*
  (append (list "." ".." "../.." "../../.." "../../../.." "../../../../..")
    *load-path*
  ) ;append
) ;set!

(import (scheme base)
  (liii check)
  (liii path)
  (liii string)
  (gfcode guard config)
) ;import
(check-set-mode! 'report-failed)

(check (string? (sh-guard-rules-dir)) => #t)
(check (string-contains? (sh-guard-rules-dir) "resources") => #t)
(check (string-contains? (sh-guard-rules-dir) "rules") => #t)

(check-report)
