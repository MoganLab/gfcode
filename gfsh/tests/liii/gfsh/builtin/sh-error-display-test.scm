;; sh-error-display
;; 向宿主 stderr（s7 内建 *stderr*）输出错误信息并换行。
;;
;; 语法
;; ----
;; (sh-error-display msg)
;;
;; 参数
;; ----
;; msg : string?
;; 错误信息文本。
;;
;; 返回值
;; -----
;; unspecified

(import (scheme base) (liii check) (liii gfsh builtin))

(check-set-mode! 'report-failed)

;; 调用不应抛错；输出走 *stderr*，不污染 stdout
(check (with-output-to-string (lambda () (sh-error-display "gfsh test error")))
  =>
  ""
) ;check

(check-report)
