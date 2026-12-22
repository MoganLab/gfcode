;; widget-visible-lines
;; 把一个 Widget 的原始行列表按宽度拆分内嵌换行并截断到显示宽度，
;; 再按 %pi-widget-max-lines（10）限高，超出追加截断提示。
;;
;; 语法
;; ----
;; (widget-visible-lines lines w)
;;
;; 参数
;; ----
;; lines : 行列表（字符串列表），原始内容不在状态层截断或改写。
;; w : integer? 显示宽度（列数）。
;;
;; 返回值
;; ----
;; list 最终行列表，每行 display-width 不超过 w；超 10 行时追加截断提示。

(import (scheme base)
  (liii check)
  (liii list)
  (liii string)
  (liii tui text-width)
  (gfcode app interactive widget-render)
) ;import
(check-set-mode! 'report-failed)

;; 短列表原样返回（按宽度截断）
(check (widget-visible-lines '("one" "two") 80) => '("one" "two"))

;; 内嵌换行拆分
(check (widget-visible-lines '("a\nb") 80) => '("a" "b"))

;; 超长中文按宽度截断
(let ((out (widget-visible-lines (list (make-string 50 #\你)) 40)))
  (check-true
    (every (lambda (l) (<= (display-width l) 40)) out)
  ) ;check-true
) ;let

;; 超过 10 行：截断到 10 行 + 提示
(let* ((lines (map number->string (iota 30))) (out (widget-visible-lines lines 80)))
  (check (length out) => 11)
  (check-true (string-contains? (list-ref out 10) "widget truncated"))
) ;let*

(check-report)
