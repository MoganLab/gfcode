;; sh-tmp-dir
;; 返回当前平台的临时目录真实绝对路径字符串，只读取环境变量，不修改环境。
;;
;; 语法
;; ----
;; (sh-tmp-dir)
;;
;; 参数
;; ----
;; 无参数。
;;
;; 返回值
;; -----
;; string?，非空绝对路径。
;; Windows 取值顺序 TMP > TEMP > TMPDIR，Linux/macOS 取值顺序
;; TMPDIR > TEMP > TMP；全部缺失或为空时回退系统临时目录
;; （path-temp-dir，Unix 即 /tmp）。

(import (scheme base)
  (liii check)
  (liii os)
  (liii path)
  (liii gfsh state)
) ;import
(check-set-mode! 'report-failed)

(define env-names '("TMP" "TEMP" "TMPDIR"))
(define saved (map (lambda (n) (cons n (getenv n))) env-names))

(define (restore-env!)
  (for-each
    (lambda (entry)
      (if (string? (cdr entry)) (putenv (car entry) (cdr entry)) (unsetenv (car entry)))
    ) ;lambda
    saved
  ) ;for-each
) ;define

(define (clear-env!)
  (for-each unsetenv env-names)
) ;define

;; 返回值始终是非空字符串，且为绝对路径。
(check-true (string? (sh-tmp-dir)))
(check-true (> (string-length (sh-tmp-dir)) 0))
(check-true (path-absolute? (path (sh-tmp-dir))))

;; 平台优先级：最高优先级的变量非空时直接采用其值。
(dynamic-wind
  clear-env!
  (lambda ()
    (if (os-windows?)
      (begin
        (putenv "TMP" "D:/primary")
        (putenv "TEMP" "C:/secondary")
        (putenv "TMPDIR" "C:/tertiary")
        (check (sh-tmp-dir) => "D:/primary")
      ) ;begin
      (begin
        (putenv "TMPDIR" "/primary")
        (putenv "TEMP" "/secondary")
        (putenv "TMP" "/tertiary")
        (check (sh-tmp-dir) => "/primary")
      ) ;begin
    ) ;if
  ) ;lambda
  restore-env!
) ;dynamic-wind

;; 高优先级缺失时回退到次优先级。
(dynamic-wind
  clear-env!
  (lambda ()
    (if (os-windows?)
      (begin
        (putenv "TEMP" "C:/secondary")
        (putenv "TMPDIR" "C:/tertiary")
        (check (sh-tmp-dir) => "C:/secondary")
      ) ;begin
      (begin
        (putenv "TEMP" "/secondary")
        (putenv "TMP" "/tertiary")
        (check (sh-tmp-dir) => "/secondary")
      ) ;begin
    ) ;if
  ) ;lambda
  restore-env!
) ;dynamic-wind

;; 空字符串视为未设置，继续向后回退。
(dynamic-wind
  clear-env!
  (lambda ()
    (if (os-windows?)
      (begin
        (putenv "TMP" "")
        (putenv "TEMP" "C:/secondary")
        (check (sh-tmp-dir) => "C:/secondary")
      ) ;begin
      (begin
        (putenv "TMPDIR" "")
        (putenv "TEMP" "/secondary")
        (check (sh-tmp-dir) => "/secondary")
      ) ;begin
    ) ;if
  ) ;lambda
  restore-env!
) ;dynamic-wind

;; 全部缺失时回退系统临时目录（path-temp-dir）。
(dynamic-wind
  clear-env!
  (lambda ()
    (check (sh-tmp-dir) => (path->string (path-temp-dir)))
  ) ;lambda
  restore-env!
) ;dynamic-wind

(check-report)
