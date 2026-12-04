;; pi-guard-write-text
;; 带失败判定的文本写入：底层返回 -1 时转成 pi 风格工具错误
;;
;; 语法
;; ----
;; (pi-guard-write-text abs-path raw-path verb content)
;;
;; 参数
;; ----
;; abs-path : string?，绝对路径
;; raw-path : string?，工具入参原样路径，仅用于报错文案
;; verb : string?，"edit" / "write"
;; content : string?，要写入的文本
;;
;; 返回值
;; ------
;; 成功时返回 path-write-text 的写入字节数（精确非负整数）；
;; 失败（只读 / 无权限 / 被占用）时抛出 error，消息为
;; "Could not <verb> file: <raw-path>. Error code: EACCES."，且文件内容保持不变。
;; 若运行环境绕过权限（如 root），探测到仍可写则跳过只读断言。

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

(let* ((p (%tmp-file "test-pi-guard-write-text.txt"))
       (_ (if (file-exists? p) (delete-file p)))
      ) ;
  ;; 成功写入：返回写入字节数
  (check (pi-guard-write-text p p "write" "hello") => 5)
  (check (path-read-text (path p)) => "hello")

  ;; 空内容写入：返回 0，同样视为成功
  (check (pi-guard-write-text p p "write" "") => 0)
  (check (path-read-text (path p)) => "")

  ;; 只读文件：写入必须抛错，且内容保持不变
  (path-write-text (path p) "readonly content")
  (%set-readonly p #t)
  (if (%writable? p "readonly content")
    (begin
      (%set-readonly p #f)
      (display "skip: read-only not enforced in this environment")
      (newline)
    ) ;begin
    (begin
      (check (%error-msg (lambda () (pi-guard-write-text p p "edit" "boom")))
        =>
        (string-append "Could not edit file: " p ". Error code: EACCES.")
      ) ;check
      (check (path-read-text (path p)) => "readonly content")
      (%set-readonly p #f)
    ) ;begin
  ) ;if
  (if (file-exists? p) (delete-file p))
) ;let*

(check-report)
