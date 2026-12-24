;; sh-map-windows-path
;; Windows 路径别名映射为真实绝对路径字符串，仅在 Windows 生效。
;;
;; 语法
;; ----
;; (sh-map-windows-path s) -> string?
;;
;; 参数
;; ----
;; s : string?
;; 待映射的路径字符串。
;;
;; 返回值
;; -----
;; string?
;; Windows 下 /tmp 与 /tmp/... 映射为 sh-ensure-tmp! 补全后 TMP 真实值拼接
;; 余下路径；/a 与 /a/... 映射为 A:/ 与 A:/...（全部 ASCII 字母盘符，大小写
;; 不敏感）；其余路径原样返回。非 Windows 原样返回。/tmp 映射（使用 TMP 语义）
;; 会按需补全 TMP；盘符映射不设置 TMP。

(import (scheme base)
  (liii check)
  (liii os)
  (liii path)
  (liii string)
  (liii gfsh state)
) ;import
(check-set-mode! 'report-failed)

(define env-names '("TMP" "TEMP" "TMPDIR"))

(define saved (map (lambda (n) (cons n (getenv n))) env-names))

(define (restore-env!)
  (for-each
    (lambda (entry)
      (if (string? (cdr entry))
        (putenv (car entry) (cdr entry))
        (unsetenv (car entry))
      ) ;if
    ) ;lambda
    saved
  ) ;for-each
) ;define

(define (clear-env!)
  (for-each unsetenv env-names)
) ;define

(define (env-non-empty name)
  (let ((v (getenv name)))
    (and (string? v) (not (string=? v "")) v)
  ) ;let
) ;define

;; 非 Windows：原样返回。
(unless (os-windows?)
  (check (sh-map-windows-path "/tmp/a.txt") => "/tmp/a.txt")
  (check (sh-map-windows-path "/d/project") => "/d/project")
) ;unless

(when (os-windows?)
  ;; /tmp 映射为 TMP 真实值拼接余下路径，缺失时按需补全。
  (dynamic-wind clear-env!
    (lambda ()
      (putenv "TMP" "D:/Temp")
      (check (sh-map-windows-path "/tmp") => "D:/Temp")
      (check (sh-map-windows-path "/tmp/a.txt") => "D:/Temp/a.txt")
    ) ;lambda
    restore-env!
  ) ;dynamic-wind

  ;; 单字母盘符：全部 A-Z，大小写不敏感，/x 与 /x/ 均映射为 X:/。
  (dynamic-wind clear-env!
    (lambda ()
      (check (sh-map-windows-path "/c") => "C:/")
      (check (sh-map-windows-path "/c/") => "C:/")
      (check (sh-map-windows-path "/c/Users/x") => "C:/Users/x")
      (check (sh-map-windows-path "/D/project") => "D:/project")
      (check (sh-map-windows-path "/z/foo") => "Z:/foo")
    ) ;lambda
    restore-env!
  ) ;dynamic-wind

  ;; /tmpfoo、/abc、/1 不误判。
  (dynamic-wind clear-env!
    (lambda ()
      (check (sh-map-windows-path "/tmpfoo") => "/tmpfoo")
      (check (sh-map-windows-path "/abc/foo") => "/abc/foo")
      (check (sh-map-windows-path "/1/foo") => "/1/foo")
      (check (sh-map-windows-path "C:/x") => "C:/x")
      (check (sh-map-windows-path "relative/a") => "relative/a")
    ) ;lambda
    restore-env!
  ) ;dynamic-wind

  ;; TMP 缺失时按需补全为系统临时目录。
  (dynamic-wind clear-env!
    (lambda ()
      (check (sh-map-windows-path "/tmp/x")
        =>
        (string-append (path->string (path-temp-dir)) "/x")
      ) ;check
      (check-true (if (env-non-empty "TMP") #t #f))
    ) ;lambda
    restore-env!
  ) ;dynamic-wind

  ;; 盘符映射不设置 TMP。
  (dynamic-wind clear-env!
    (lambda ()
      (sh-map-windows-path "/c/foo")
      (check-false (if (env-non-empty "TMP") #t #f))
    ) ;lambda
    restore-env!
  ) ;dynamic-wind
) ;when

(check-report)
