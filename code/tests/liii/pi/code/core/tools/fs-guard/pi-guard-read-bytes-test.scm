;; pi-guard-read-bytes
;; 带失败判定的二进制读取：底层返回 #f 时转成 pi 风格工具错误
;;
;; 语法
;; ----
;; (pi-guard-read-bytes abs-path raw-path verb)
;;
;; 参数
;; ----
;; abs-path : string?，绝对路径
;; raw-path : string?，工具入参原样路径，仅用于报错文案
;; verb : string?，通常是 "read"
;;
;; 返回值
;; ------
;; 成功时返回文件内容字节向量；底层读取失败（path-read-bytes 返回 #f，例如无读权限）
;; 时抛出 error，消息为 "Could not <verb> file: <raw-path>. Error code: EACCES."。
;; 路径不存在时底层抛出的 file-not-found-error 原样透传，不被吞掉。
;; 不可读场景在 Windows 上难以稳定构造，仅在 POSIX 上断言；探测到仍可读（如 root）时跳过。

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

(let* ((p (%tmp-file "test-pi-guard-read-bytes.txt"))
       (content "guard bytes")
       (_ (if (file-exists? p) (delete-file p)))
       (_ (path-write-text (path p) content))
      ) ;
  ;; 正常读取：返回字节向量
  (let ((bytes (pi-guard-read-bytes p p "read")))
    (check-true (bytevector? bytes))
    (check (bytevector-length bytes) => (string-length content))
    (check (bytevector-u8-ref bytes 0) => 103)
  ) ;let

  ;; 只读（不可写）文件仍然可读：守卫不应误判
  (if (os-windows?)
    (os-call (string-append "attrib +R \"" p "\""))
    (os-call (string-append "chmod a-w \"" p "\""))
  ) ;if
  (check-true (bytevector? (pi-guard-read-bytes p p "read")))
  (if (os-windows?)
    (os-call (string-append "attrib -R \"" p "\""))
    (os-call (string-append "chmod u+w \"" p "\""))
  ) ;if

  ;; 路径不存在：底层 file-not-found-error 透传
  (let ((missing (string-append p "-missing")))
    (check-catch 'file-not-found-error (pi-guard-read-bytes missing missing "read"))
  ) ;let

  ;; 不可读文件：仅 POSIX 断言，探测到仍可读时跳过
  (unless (os-windows?)
    (os-call (string-append "chmod 000 \"" p "\""))
    (if (bytevector? (path-read-bytes (path p)))
      (begin
        (os-call (string-append "chmod 644 \"" p "\""))
        (display "skip: unreadable not enforced in this environment")
        (newline)
      ) ;begin
      (begin
        (check (%error-msg (lambda () (pi-guard-read-bytes p p "read")))
          =>
          (string-append "Could not read file: " p ". Error code: EACCES.")
        ) ;check
        (os-call (string-append "chmod 644 \"" p "\""))
      ) ;begin
    ) ;if
  ) ;unless

  (if (file-exists? p) (delete-file p))
) ;let*

(check-report)
