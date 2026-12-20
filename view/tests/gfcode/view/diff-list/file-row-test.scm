;; file-row
;; 渲染文件列表中的一行，含全局编号、路径和增删统计条。选中行带高亮标记。
;;
;; 语法
;; ----
;; (file-row index path stats width selected?)
;;
;; 参数
;; ----
;; index：从 1 开始的文件编号。
;; path：工作区路径字符串或 #f。
;; stats：(added removed binary?) 三元列表。
;; width：行总宽度。
;; selected?：是否为当前选中行。
;;
;; 返回值
;; ----
;; 定宽的单行字符串（含 ANSI 着色），其 display-width 不超过 width。
;; 选中行包含 ❯ 标记和 %fg-accent 高亮。

(import (scheme base)
  (liii check)
  (liii string)
  (liii tui text-width)
  (gfcode view diff-list)
  (gfcode view theme)
) ;import
(check-set-mode! 'report-failed)

(define (strip s)
  (strip-ansi s)
) ;define

(check
  (display-width (strip (file-row 1 "a.txt" (list 2 1 #f) 80 #f)))
  =>
  80
) ;check
(check-true
  (string-contains? (strip (file-row 1 "a.txt" (list 2 1 #f) 80 #f)) "1")
) ;check-true
(check-false
  (string-contains? (strip (file-row 1 "a.txt" (list 2 1 #f) 80 #f)) "❯")
) ;check-false

(let ((row (file-row 3 "a.md" (list 4 0 #f) 80 #t)))
  (check (display-width (strip row)) => 80)
  (check-true (string-contains? row "❯"))
  (check-true (string-contains? row %fg-accent))
) ;let

(let ((row (file-row 1 #f (list 0 0 #t) 80 #f)))
  (check-true (string-contains? (strip row) "(unknown)"))
) ;let

(check
  (display-width (strip (file-row 12 "long-path.scm" (list 10 5 #f) 40 #f)))
  =>
  40
) ;check

(check-report)
