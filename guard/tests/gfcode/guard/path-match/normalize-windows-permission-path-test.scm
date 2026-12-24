;; normalize-windows-permission-path
;; Windows 权限层把 POSIX/MSYS 风格路径解析为真实绝对路径，供 Guard 权限匹配。
;; 仅在权限层生效，不改写原始 AST 或执行 argv。
;;
;; 语法
;; ----
;; (normalize-windows-permission-path s)
;;
;; 参数
;; ----
;; s : string?
;; 待规范化的路径字符串。
;;
;; 返回值
;; -----
;; string?
;; Windows 下：/tmp 与 /tmp/... 展开为 sh-ensure-tmp! 补全后 TMP 的真实值拼接
;; 余下路径；/a 与 /a/... 映射为 A:/ 与 A:/...（全部 ASCII 字母盘符，输入大小写
;; 不敏感）；其余路径原样返回。非 Windows 原样返回。
;; /tmp 展开（使用 TMP 语义）会按需补全 TMP；盘符映射不设置 TMP。

(import (scheme base)
  (liii check)
  (liii os)
  (liii path)
  (liii string)
  (liii gfsh state)
  (gfcode guard path-match)
) ;import
(check-set-mode! 'report-failed)

(define env-names '("TMP" "TEMP" "TMPDIR"))

(define saved (map (lambda (n) (cons n (getenv n))) env-names))

(define (env-non-empty name)
  (let ((v (getenv name)))
    (and (string? v) (not (string=? v "")) v)
  ) ;let
) ;define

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

;; 非 Windows：原样返回。
(unless (os-windows?)
  (check (normalize-windows-permission-path "/tmp/a.txt") => "/tmp/a.txt")
  (check (normalize-windows-permission-path "/d/project") => "/d/project")
  (check (normalize-windows-permission-path "C:/Users/x") => "C:/Users/x")
  (check (normalize-windows-permission-path "relative/a") => "relative/a")
) ;unless

(when (os-windows?)
  ;; /tmp 与 /tmp/...：展开为 TMP 真实值拼接余下路径；TMP 缺失时按需补全。
  (dynamic-wind clear-env!
    (lambda ()
      (putenv "TMP" "D:/Temp")
      (check (normalize-windows-permission-path "/tmp") => "D:/Temp")
      (check (normalize-windows-permission-path "/tmp/a.txt") => "D:/Temp/a.txt")
      (check (normalize-windows-permission-path "/tmp/sub/b") => "D:/Temp/sub/b")
    ) ;lambda
    restore-env!
  ) ;dynamic-wind

  ;; /tmpfoo、/abc、/1 不误判为 tmp 或盘符。
  (dynamic-wind clear-env!
    (lambda ()
      (check (normalize-windows-permission-path "/tmpfoo") => "/tmpfoo")
      (check (normalize-windows-permission-path "/abc/foo") => "/abc/foo")
      (check (normalize-windows-permission-path "/1/foo") => "/1/foo")
    ) ;lambda
    restore-env!
  ) ;dynamic-wind

  ;; 单字母盘符：全部 A-Z，输入大小写不敏感，/x 与 /x/ 均映射为 X:/。
  (dynamic-wind clear-env!
    (lambda ()
      (check (normalize-windows-permission-path "/c") => "C:/")
      (check (normalize-windows-permission-path "/c/") => "C:/")
      (check (normalize-windows-permission-path "/c/Users/darcy") => "C:/Users/darcy")
      (check (normalize-windows-permission-path "/D/project") => "D:/project")
      (check (normalize-windows-permission-path "/z/foo") => "Z:/foo")
      (check (normalize-windows-permission-path "/a") => "A:/")
      (check (normalize-windows-permission-path "/a/b") => "A:/b")
    ) ;lambda
    restore-env!
  ) ;dynamic-wind

  ;; Windows 原生路径、相对路径原样返回。
  (dynamic-wind clear-env!
    (lambda ()
      (check (normalize-windows-permission-path "C:/Users/x") => "C:/Users/x")
      (check (normalize-windows-permission-path "C:\\Users\\x") => "C:\\Users\\x")
      (check (normalize-windows-permission-path "relative/a") => "relative/a")
      (check (normalize-windows-permission-path "./a") => "./a")
    ) ;lambda
    restore-env!
  ) ;dynamic-wind

  ;; TMP 缺失时展开 /tmp 会按需补全，结果为真实临时目录。
  (dynamic-wind clear-env!
    (lambda ()
      (check (normalize-windows-permission-path "/tmp/x")
        =>
        (string-append (path->string (path-temp-dir)) "/x")
      ) ;check
      (check-true (if (env-non-empty "TMP") #t #f))
    ) ;lambda
    restore-env!
  ) ;dynamic-wind

  ;; /tmp 缺失尾部斜杠：余下部分为空，结果即 TMP 真实值。
  (dynamic-wind clear-env!
    (lambda ()
      (putenv "TMP" "C:/Temp")
      (check (normalize-windows-permission-path "/tmp/") => "C:/Temp/")
    ) ;lambda
    restore-env!
  ) ;dynamic-wind

  ;; 盘符映射不设置 TMP。
  (dynamic-wind clear-env!
    (lambda ()
      (normalize-windows-permission-path "/c/foo")
      (check-false (if (env-non-empty "TMP") #t #f))
    ) ;lambda
    restore-env!
  ) ;dynamic-wind
) ;when

(check-report)
