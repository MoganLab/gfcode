;; windows-pathext-list
;; 读取 Windows PATHEXT 环境变量，返回小写扩展名列表（含点）。
;;
;; 语法
;; ----
;; (windows-pathext-list)
;;
;; 参数
;; ----
;; 无参数。
;;
;; 返回值
;; ----
;; (list-of string?)
;; PATHEXT 已设置时返回其按分号拆分的小写扩展名列表；
;; 未设置时返回默认 '(".com" ".exe" ".bat" ".cmd")。非 Windows 平台
;; 仍可调用，PATHEXT 通常未设置时返回上述默认列表。

(import (scheme base)
  (scheme char)
  (liii check)
  (liii os)
  (liii string)
  (liii gfsh lookup)
) ;import

(check-set-mode! 'report-failed)

(let ((exts (windows-pathext-list)))
  ;; 返回值必为非空字符串列表，每项以点开头且为小写
  (check-true (and (list? exts) (not (null? exts))))
  (for-each
    (lambda (e)
      (check-true (string? e))
      (check-true (> (string-length e) 0))
      (check (string-ref e 0) => #\.)
      (check-true (string=? e (string-downcase e)))
    ) ;lambda
    exts
  ) ;for-each
) ;let

;; PATHEXT 未设置时走默认四项（CI 上 PATHEXT 通常未设，非 Windows 分支）
(when (not (getenv "PATHEXT"))
  (check (windows-pathext-list) => '(".com" ".exe" ".bat" ".cmd"))
) ;when

(check-report)
