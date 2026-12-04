;; pi-execute-write
;; 写入文件内容
;;
;; 语法
;; ----
;; (pi-execute-write args)
;;
;; 参数
;; ----
;; args : list?，工具参数
;;
;; 返回值
;; ------
;; record?，工具结果；写入失败（目标只读 / 无权限 / 被占用）时抛出错误。

(import (liii check)
  (liii string)
  (liii path)
  (liii os)
  (liii pi code core tools)
  (scheme file)
) ;import

(check-set-mode! 'report-failed)

;; 只读属性开关：Windows 用 attrib，POSIX 用 chmod

(define (%set-readonly p on?)
  (if (os-windows?)
    (os-call (string-append "attrib " (if on? "+R" "-R") " \"" p "\""))
    (os-call (string-append "chmod " (if on? "a-w" "u+w") " \"" p "\""))
  ) ;if
) ;define

;; 探测当前环境是否真的禁止写入（root 等会绕过权限）

(define (%writable? p content)
  (let ((r (path-write-text (path p) content)))
    (and (exact-integer? r) (>= r 0))
  ) ;let
) ;define

;; pi-execute-write
;; 执行 write 工具将内容写入指定文件。
(let* ((target (path->string (path-join (path-temp-dir) "test-pi-write.txt")))
       (_ (if (file-exists? target) (delete-file target) #t))
       (res
         (pi-execute-write `(("path" . ,target) ("content" . "hello write")))
       ) ;res
      ) ;
  (check-true (string? res))
  (check (file-exists? target) => #t)
  (delete-file target)
) ;let*

;; 写入、读取、覆盖与参数错误
(let ((test-write-file "tests/liii/pi-write-fixture/sub/test.txt"))
  (let ((msg (pi-execute-write (list (cons "path" test-write-file) (cons "content" "hello write tool\nline 2"))
             ) ;pi-execute-write
        ) ;msg
       ) ;
    (check msg => (string-append "Successfully wrote to " test-write-file))
    (let ((content (pi-execute-read (list (cons "path" test-write-file)))))
      (check content => "hello write tool\nline 2")
    ) ;let
  ) ;let
  (let ((msg (pi-execute-write (list (cons "path" test-write-file) (cons "content" "overwritten content"))
             ) ;pi-execute-write
        ) ;msg
       ) ;
    (check msg => (string-append "Successfully wrote to " test-write-file))
    (let ((content (pi-execute-read (list (cons "path" test-write-file)))))
      (check content => "overwritten content")
    ) ;let
  ) ;let
  (delete-file test-write-file)
  (delete-file "tests/liii/pi-write-fixture/sub")
  (delete-file "tests/liii/pi-write-fixture")
) ;let

(check-catch 'error (pi-execute-write '(("path" . "foo.txt"))))
(check-catch 'error (pi-execute-write '(("content" . "hello"))))
(check-catch 'error
  (pi-execute-write '(("path" . "foo.txt") ("content" . "bar")) :timed-out? #t)
) ;check-catch

;; 目标已存在且只读：写入必须报错，而不是返回 "Successfully wrote to ..."
(let* ((target (path->string (path-join (path-temp-dir) "test-pi-write-readonly.txt")))
       (content "readonly content")
       (_ (if (file-exists? target) (delete-file target)))
       (_ (path-write-text (path target) content))
      ) ;
  (%set-readonly target #t)
  (if (%writable? target content)
    (begin
      (%set-readonly target #f)
      (display "skip: read-only not enforced in this environment")
      (newline)
    ) ;begin
    (begin
      (check-catch 'error
        (pi-execute-write (list (cons "path" target) (cons "content" "boom")))
      ) ;check-catch
      ;; 失败时文件内容保持不变
      (check (path-read-text (path target)) => content)
      (%set-readonly target #f)
    ) ;begin
  ) ;if
  (if (file-exists? target) (delete-file target))
) ;let*

(check-report)
