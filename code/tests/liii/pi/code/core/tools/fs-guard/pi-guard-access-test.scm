;; pi-guard-access
;; 读写权限预检：不可访问时抛 pi 风格工具错误
;;
;; 语法
;; ----
;; (pi-guard-access abs-path raw-path verb mode)
;;
;; 参数
;; ----
;; abs-path : string?，绝对路径
;; raw-path : string?，工具入参原样路径，仅用于报错文案
;; verb : string?，"edit" / "write" / "read"
;; mode : symbol?，'R_OK 或 'W_OK
;;
;; 返回值
;; ------
;; 可访问时返回 #t；不可访问时抛出 error，消息为
;; "Could not <verb> file: <raw-path>. Error code: EACCES."。
;; 只读文件（Windows attrib +R / POSIX chmod a-w）上 'W_OK 抛错而 'R_OK 仍通过；
;; 若运行环境绕过权限（如 root），探测到仍可写则跳过该断言。

(import (liii check)
  (liii string)
  (liii path)
  (liii os)
  (liii pi code core tools fs-guard)
) ;import

(check-set-mode! 'report-failed)

(define (%tmp-file name)
  (path->string (path-join (path-temp-dir) name))
) ;define

(define (%set-readonly p on?)
  (if (os-windows?)
    (os-call (string-append "attrib " (if on? "+R" "-R") " \"" p "\""))
    (os-call (string-append "chmod " (if on? "a-w" "u+w") " \"" p "\""))
  ) ;if
) ;define

(define (%writable? p content)
  (let ((r (path-write-text (path p) content)))
    (and (exact-integer? r) (>= r 0))
  ) ;let
) ;define

(define (%error-msg thunk)
  (catch #t
    thunk
    (lambda (tag . info)
      (cond ((and (pair? info) (pair? (car info)) (string? (caar info))) (caar info))
            ((and (pair? info) (string? (car info))) (car info))
            (else "")
      ) ;cond
    ) ;lambda
  ) ;catch
) ;define

(let* ((p (%tmp-file "test-pi-guard-access.txt"))
       (content "guard access")
       (_ (if (file-exists? p) (delete-file p)))
       (_ (path-write-text (path p) content))
      ) ;
  ;; 普通可写文件：R_OK / W_OK 都通过
  (check-true (pi-guard-access p p "write" 'R_OK))
  (check-true (pi-guard-access p p "write" 'W_OK))

  ;; 不存在的路径：抛错
  (let ((missing (string-append p "-missing")))
    (check-catch 'error (pi-guard-access missing missing "read" 'R_OK))
  ) ;let

  ;; 只读文件：W_OK 抛错且文案对齐 pi，R_OK 仍通过
  (%set-readonly p #t)
  (if (%writable? p content)
    (begin
      (%set-readonly p #f)
      (display "skip: read-only not enforced in this environment")
      (newline)
    ) ;begin
    (begin
      (check (%error-msg (lambda () (pi-guard-access p p "write" 'W_OK)))
        =>
        (string-append "Could not write file: " p ". Error code: EACCES.")
      ) ;check
      (check-true (pi-guard-access p p "read" 'R_OK))
      (%set-readonly p #f)
    ) ;begin
  ) ;if
  (if (file-exists? p) (delete-file p))
) ;let*

(check-report)
