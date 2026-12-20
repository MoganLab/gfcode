;; summary-line
;; 渲染所有文件的总变更统计行。
;;
;; 语法
;; ----
;; (summary-line file-stats width)
;;
;; 参数
;; ----
;; file-stats：每个元素为 (added removed binary?) 的列表。
;; width：行总宽度。
;;
;; 返回值
;; ----
;; 带弱化色的定宽字符串，内容形如 "16 files changed, 562 insertions, 54 deletions"。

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

(let ((line (summary-line (list (list 2 1 #f) (list 3 0 #f)) 80)))
  (check-true (<= (display-width (strip line)) 80))
  (check-true (string-contains? (strip line) "2 files changed"))
  (check-true (string-contains? (strip line) "5 insertions"))
  (check-true (string-contains? (strip line) "1 deletion"))
) ;let

(let ((line (summary-line (list (list 0 0 #f)) 80)))
  (check-true (string-contains? (strip line) "1 file changed"))
) ;let

(let ((line (summary-line (list (list 1 1 #f)) 80)))
  (check-true (string-contains? (strip line) "1 file changed"))
  (check-true (string-contains? (strip line) "1 insertion"))
  (check-true (string-contains? (strip line) "1 deletion"))
) ;let

(let ((line (summary-line (list (list 0 0 #f)) 20)))
  (check-true (<= (display-width (strip line)) 20))
) ;let

(check-report)
