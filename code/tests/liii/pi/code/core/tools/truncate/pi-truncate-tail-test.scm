;; pi-truncate-tail
;; 保留尾部内容截断文本
;;
;; 语法
;; ----
;; (pi-truncate-tail ...)
;;
;; 参数
;; ----
;; 见各断言场景
;;
;; 返回值
;; ------
;; 见各断言场景

(import (liii pi ai tools trunc-result)
  (liii check)
  (liii unicode)
  (liii pi code core session-manager)
  (liii pi code core tools)
) ;import

(check-set-mode! 'report-failed)

;; pi-truncate-tail
;; 保留尾部内容截断文本。
(let ((res (pi-truncate-tail "line1\nline2" 10 1000)))
  (check (pi-trunc-result-truncated res) => #f)
) ;let

(let* ((text "line1\nline2\nline3\nline4\nline5")
       (res (pi-truncate-tail text 2 1000))
      ) ;
  (check (pi-trunc-result-truncated res) => #t)
  (check (pi-trunc-result-truncated-by res) => 'lines)
  (check (pi-trunc-result-total-lines res) => 5)
  (check (pi-trunc-result-output-lines res) => 2)
  (check (pi-trunc-result-content res) => "line4\nline5")
) ;let*

(let* ((text "12345\n67890\nabcde") (res (pi-truncate-tail text 100 12)))
  (check (pi-trunc-result-truncated res) => #t)
  (check (pi-trunc-result-truncated-by res) => 'bytes)
  (check (pi-trunc-result-content res) => "67890\nabcde")
) ;let*

;; 单行多字节字符超过 max-bytes：按字节截取尾部，须落在完整字符边界，
;; 结果为合法 UTF-8 且 out-bytes 不超过 max-bytes。
(let* ((line (make-string 100 #\中))
       (res (pi-truncate-tail line 1000 50))
       (out (pi-trunc-result-content res))
      ) ;
  (check (pi-trunc-result-truncated res) => #t)
  (check (pi-trunc-result-truncated-by res) => 'bytes)
  (check (pi-trunc-result-last-line-partial? res) => #t)
  (check (pi-trunc-result-output-lines res) => 1)
  (check (utf8-replace-invalid out) => out)
  (check (<= (pi-trunc-result-output-bytes res) 50) => #t)
) ;let*

(check-report)
