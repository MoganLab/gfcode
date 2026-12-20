;; file-row, file-window, summary-line, diff-title-line, own-number->string, markdown-suffix?
;; 渲染差异阅读器底部文件列表的辅助函数。
;;
;; 语法
;; ----
;; (file-row index path stats width selected?)
;; (file-window selected total maxn)
;; (summary-line file-stats width)
;; (diff-title-line label path selected nfiles mode width)
;; (own-number->string n)
;; (markdown-suffix? path)
;;
;; 参数
;; ----
;; index、selected：从 1 开始的文件编号（own-number->string 接受任意非负整数）。
;; path：工作区路径或 #f；stats：(added removed binary?)。
;; file-stats：stats 列表的列表；mode：'diff 或 'file。
;;
;; 返回值
;; ----
;; file-row 返回定宽的单行字符串（含 ANSI 着色）。
;; file-window 返回两个值：可见窗口的起止索引。
;; summary-line、diff-title-line 返回定宽单行字符串。
;; own-number->string 返回十进制字符串。markdown-suffix? 返回布尔值。

(import (scheme base)
  (liii check)
  (liii string)
  (liii tui text-width)
  (gfcode view diff-list)
  (gfcode view theme)
) ;import
(check-set-mode! 'report-failed)

(define (strip s) (strip-ansi s))

(check (own-number->string 0) => "0")
(check (own-number->string 7) => "7")
(check (own-number->string 42) => "42")

(check (markdown-suffix? "README.md") => #t)
(check (markdown-suffix? "a/b.MD") => #t)
(check (markdown-suffix? "notes.markdown") => #t)
(check (markdown-suffix? "code.scm") => #f)
(check (markdown-suffix? "noext") => #f)

(let-values (((start end) (file-window 0 3 5)))
  (check start => 0)
  (check end => 3))
(let-values (((start end) (file-window 5 8 5)))
  (check start => 3)
  (check end => 8))
(let-values (((start end) (file-window 2 8 5)))
  (check (- end start) => 5))

(let ((row (file-row 1 "a.txt" (list 2 1 #f) 80 #f)))
  (check (display-width (strip row)) => 80)
  (check-true (string-contains? (strip row) "1"))
  (check-false (string-contains? (strip row) "❯")))
(let ((row (file-row 3 "a.md" (list 4 0 #f) 80 #t)))
  (check (display-width (strip row)) => 80)
  (check-true (string-contains? row "❯"))
  (check-true (string-contains? row %fg-accent)))
(let ((row (file-row 1 #f (list 0 0 #t) 80 #f)))
  (check-true (string-contains? (strip row) "(unknown)")))

(let ((line (summary-line (list (list 2 1 #f) (list 3 0 #f)) 80)))
  (check-true (<= (display-width (strip line)) 80))
  (check-true (string-contains? (strip line) "2 files changed"))
  (check-true (string-contains? (strip line) "5 insertions"))
  (check-true (string-contains? (strip line) "1 deletion")))
(let ((line (summary-line (list (list 0 0 #f)) 80)))
  (check-true (string-contains? (strip line) "1 file changed")))

(let ((line (diff-title-line "Git Diff: main" "a.md" 0 1 'diff 80)))
  (check (display-width (strip line)) => 80)
  (check-true (string-contains? (strip line) "Git Diff: main"))
  (check-true (string-contains? (strip line) "a.md"))
  (check-true (string-contains? (strip line) "1/1"))
  (check-true (string-contains? (strip line) "v view")))
(let ((line (diff-title-line "Git Diff: main" "a.md" 2 5 'file 80)))
  (check-true (string-contains? (strip line) "File:"))
  (check-true (string-contains? (strip line) "3/5"))
  (check-true (string-contains? (strip line) "v diff")))

(check-report)
