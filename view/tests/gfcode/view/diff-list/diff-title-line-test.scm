;; diff-title-line
;; 渲染差异阅读器顶部的标题行，含标题、当前文件路径、序号和快捷键提示。
;;
;; 语法
;; ----
;; (diff-title-line label path selected nfiles mode width)
;;
;; 参数
;; ----
;; label：标题；path：文件路径或 #f。
;; selected：当前文件索引（从 0 开始）；nfiles：文件总数。
;; mode：'diff 或 'file，决定提示语和前缀。
;; width：行总宽度。
;;
;; 返回值
;; ----
;; 带强调色和粗体的定宽字符串。diff 模式提示 v view，file 模式提示 v diff。

(import (scheme base)
  (liii check)
  (liii string)
  (liii tui text-width)
  (gfcode view diff-list)
) ;import
(check-set-mode! 'report-failed)

(define (strip s)
  (strip-ansi s)
) ;define

(let ((line (diff-title-line "Git Diff: main" "a.md" 0 1 'diff 80)))
  (check (display-width (strip line)) => 80)
  (check-true (string-contains? (strip line) "Git Diff: main"))
  (check-true (string-contains? (strip line) "a.md"))
  (check-true (string-contains? (strip line) "1/1"))
  (check-true (string-contains? (strip line) "v view"))
) ;let

(let ((line (diff-title-line "Git Diff: main" "a.md" 2 5 'file 80)))
  (check (display-width (strip line)) => 80)
  (check-true (string-contains? (strip line) "File:"))
  (check-true (string-contains? (strip line) "3/5"))
  (check-true (string-contains? (strip line) "v diff"))
) ;let

(let ((line (diff-title-line "D" #f 0 1 'diff 80)))
  (check-true (string-contains? (strip line) "file 1"))
) ;let

(let ((line (diff-title-line "D" "x.md" 0 1 'diff 20)))
  (check-true (<= (display-width (strip line)) 20))
) ;let

(check-report)
