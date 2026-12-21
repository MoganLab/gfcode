;; pi-truncate-line
;; 按单行最大长度截断文本行
;;
;; 语法
;; ----
;; (pi-truncate-line ...)
;;
;; 参数
;; ----
;; 见各断言场景
;;
;; 返回值
;; ------
;; 见各断言场景

(import (liii check)
  (liii unicode)
  (only (liii base) byte-vector->string)
  (liii pi code core tools)
) ;import

(check-set-mode! 'report-failed)

;; pi-truncate-line
;; 针对单行长文本进行最大长度截断。
(let-values (((line truncated?) (pi-truncate-line "hello world")))
  (check line => "hello world")
  (check truncated? => #f)
) ;let-values

(let* ((long-line (make-string 600 #\a)))
  (let-values (((line truncated?) (pi-truncate-line long-line)))
    (check (string-length line) => 500)
    (check truncated? => #t)
  ) ;let-values
) ;let*

;; 多字节字符：字节截断可能落在字符中间产生非法 UTF-8，截断结果必须是合法 UTF-8
(let* ((long-line (string-append (make-string 40 #\a) (make-string 480 #\中))))
  (let-values (((line truncated?) (pi-truncate-line long-line)))
    (check truncated? => #t)
    (check (utf8-replace-invalid line) => line)
  ) ;let-values
) ;let*

;; 非法 UTF-8 字节输入：非法序列替换为 U+FFFD，不抛错
(let* ((bad (string-append (make-string 50 #\a) (byte-vector->string (bytevector 128 129)))
       ) ;bad
      ) ;
  (let-values (((line truncated?) (pi-truncate-line bad 60)))
    (check truncated? => #f)
    (check (string-length line) => 56)
    (check (utf8-replace-invalid line) => line)
  ) ;let-values
) ;let*

(check-report)
