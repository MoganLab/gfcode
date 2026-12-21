;; pi-truncate-for-summary
;; 按长度上限截断用于摘要的文本。
;;
;; 语法
;; ----
;; (pi-truncate-for-summary text max-chars)
;;
;; 参数
;; ----
;; text : string
;; 待截断文本。
;;
;; max-chars : integer
;; 最大字符数（按 Unicode 码点计数）。
;;
;; 返回值
;; ----
;; string
;; 截断后的文本。长度按 Unicode 码点计算，避免在多字节字符
;; （中文、emoji 等）中间截断产生非法 UTF-8 字节序列。

(import (liii check)
  (liii string)
  (liii unicode)
  (liii pi code core compaction serialize)
) ;import

(check-set-mode! 'report-failed)

;; ASCII 文本：短于上限直接返回原串
(let ((long (make-string 30 #\x)))
  (check (pi-truncate-for-summary "short" 10) => "short")
  (check (pi-truncate-for-summary long 10)
    =>
    (string-append (make-string 10 #\x) "\n\n[... 20 more characters truncated]")
  ) ;check
) ;let

;; 恰好等于上限：不截断，返回原串
(check (pi-truncate-for-summary "恰好十个字符" 6) => "恰好十个字符")

;; 中文文本：截断点落在完整字符边界
(let* ((text "一二三四五六七八九十") (out (pi-truncate-for-summary text 5)))
  (check (utf8-substring out 0 5) => "一二三四五")
  (check (string-ends? out "\n\n[... 5 more characters truncated]") => #t)
  ;; 结果始终是合法 UTF-8
  (check (utf8-replace-invalid out) => out)
) ;let*

;; emoji（四字节 UTF-8）不会被拆断
(let* ((text "😀😁😂😃😄😅") (out (pi-truncate-for-summary text 3)))
  (check (utf8-substring out 0 3) => "😀😁😂")
  (check (string-ends? out "\n\n[... 3 more characters truncated]") => #t)
  (check (utf8-replace-invalid out) => out)
) ;let*

;; 复现自动压缩 HTTP 400 的场景：1998 个 ASCII 字符后接中文，
;; 字节数超过 2000 但码点数恰好等于上限，必须不截断且保持合法 UTF-8。
(let* ((text (string-append (make-string 1998 #\a) "中文"))
       (out (pi-truncate-for-summary text 2000))
      ) ;
  (check (utf8-string-length text) => 2000)
  (check out => text)
  (check (utf8-replace-invalid out) => out)
) ;let*

;; 码点数刚好超过上限一位：截断后保留 2000 个码点，且边界处的中文字符完整。
(let* ((text (string-append (make-string 1998 #\a) "中文尾"))
       (out (pi-truncate-for-summary text 2000))
      ) ;
  (check (utf8-string-length text) => 2001)
  (check (utf8-substring out 0 2000)
    =>
    (string-append (make-string 1998 #\a) "中文")
  ) ;check
  (check (string-ends? out "\n\n[... 1 more characters truncated]") => #t)
  (check (utf8-replace-invalid out) => out)
) ;let*

;; 中英文混合：截断点回退到上一处完整字符
(let* ((text "abc中文def中文") (out (pi-truncate-for-summary text 5)))
  (check (utf8-substring out 0 5) => "abc中文")
  (check (string-ends? out "\n\n[... 5 more characters truncated]") => #t)
  (check (utf8-replace-invalid out) => out)
) ;let*

(check-report)
