;; sh-find-resolution-message
;; 返回 GNU find 缺失时的统一报错文案（含 scoop 安装指引）。
;;
;; 语法
;; ----
;; (sh-find-resolution-message)
;;
;; 参数
;; ----
;; 无参数。
;;
;; 返回值
;; ----
;; string?
;; 含 `scoop install main/uutils-findutils` 指引的报错文案，
;; 供执行路径（environment-error）与查询路径（type/which stderr）共用。

(import (scheme base) (liii check) (liii string) (liii gfsh resolve))

(check-set-mode! 'report-failed)

(check-true (string? (sh-find-resolution-message)))
(check-true (string-contains? (sh-find-resolution-message)
              "scoop install main/uutils-findutils"
            ) ;string-contains?
) ;check-true
(check-true (string-contains? (sh-find-resolution-message) "Windows native find.exe")
) ;check-true

(check-report)
