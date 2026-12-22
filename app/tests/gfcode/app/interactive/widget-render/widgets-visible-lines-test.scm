;; widgets-visible-lines
;; 多个 Widget 的全部可见行列表，按顺序拼接，每个 Widget 独立限高。
;;
;; 语法
;; ----
;; (widgets-visible-lines widget-line-lists w)
;;
;; 参数
;; ----
;; widget-line-lists : list of 行列表，每个元素是一个 Widget 的原始行列表。
;; w : integer? 显示宽度（列数）。
;;
;; 返回值
;; ----
;; list 拼接后的行列表，每个 Widget 独立按 widget-visible-lines 处理。

(import (scheme base)
  (liii check)
  (liii list)
  (liii tui text-width)
  (gfcode app interactive widget-render)
) ;import
(check-set-mode! 'report-failed)

(check (widgets-visible-lines '() 80) => '())

(check (widgets-visible-lines '(("a" "b") ("c")) 80) => '("a" "b" "c"))

;; 多个 Widget 各自限高
(let* ((lst (list (map number->string (iota 30)) '("after")))
       (out (widgets-visible-lines lst 80))
      ) ;
  (check (length out) => 12)
  (check (list-ref out 11) => "after")
) ;let*

(check-report)
