;; make-diff-preview
;; 验证 diff 阅读器的整页滚动：空格和 PgDn 向下翻页，PgUp 向上翻页。
;;
;; 语法
;; ----
;; (make-diff-preview term title lines on-finish [:height mode] [:standalone? flag] [:toplevel dir])
;;
;; 参数
;; ----
;; term 提供终端尺寸；title 是标题；lines 是原始 diff 行；on-finish 接收退出结果。
;; height 保留，默认 full；standalone? 默认 #t；toplevel 用于读取工作区文件全文。
;;
;; 返回值
;; ----
;; TUI 组件。翻页步长等于正文可视行数，到达首尾时停止，不切换文件。

(import (scheme base)
  (liii check)
  (liii tui component)
  (liii tui terminal)
  (liii tui text-width)
  (gfcode view preview)
  (gfcode view diff-preview)
) ;import
(check-set-mode! 'report-failed)

;; 两个文件、终端高 10 行时，正文每页 4 行；末页只剩 1 行新内容。
(let* ((term (make-virtual-terminal 80 10))
       (lines '("diff --git a/a b/a" "--- a/a" "+++ b/a" "@@ -1 +1,8 @@" "-old"
                "+one" "+two" "+three" "+four" "+five" "+six" "+seven" "+eight"
                "diff --git a/b b/b" "--- a/b" "+++ b/b" "@@ -1 +1 @@" "-old"
                "+new")
       ) ;lines
       (comp (make-diff-preview term "D" lines (lambda (v) #t)))
      ) ;
  (define (snapshot)
    (map strip-ansi (component-render comp 80))
  ) ;define
  (define (press key)
    (component-handle-input comp key)
    (snapshot)
  ) ;define
  (define first (snapshot))
  (check (press 'page-up) => first)
  (let ((second (press 'page-down)))
    (check (list-ref second 2) => "-old")
    (check (press 'page-up) => first)
    (for-each (lambda (key) (check (press key) => second) (check (press 'page-up) => first))
      '(" " #\space space)
    ) ;for-each
  ) ;let
  (press " ")
  (check (list-ref (press 'page-down) 2) => "+four")
  (let ((last (press 'page-down)))
    (check (list-ref last 2) => "+five")
    (check (list-ref last 5) => "+eight")
    (check (car last) => (car first))
    (check (list-tail last 6) => (list-tail first 6))
    (check (press " ") => last)
    (check (press 'page-down) => last)
  ) ;let
  (check (list-ref (press 'page-up) 2) => "+one")
) ;let*

(check-report)
