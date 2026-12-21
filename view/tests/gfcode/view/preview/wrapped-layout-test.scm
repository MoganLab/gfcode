;; wrapped-layout
;; 将逻辑行列表包装为按终端宽度折行的布局函数，供预览组件与差异全文视图共用。
;;
;; 语法
;; ----
;; (wrapped-layout lines)
;;
;; 参数
;; ----
;; lines : (list string ...)
;; 原始逻辑行列表。
;;
;; 返回值
;; ----
;; (width -> (list string ...))
;; 接受终端宽度、返回折行后行列表的过程。

(import (scheme base)
  (liii check)
  (liii tui text-width)
  (gfcode view preview)
) ;import
(check-set-mode! 'report-failed)

(let ((layout (wrapped-layout '("hello world" "abc"))))
  (check (layout 5) => '("hello" "world" "abc"))
  (check (layout 80) => '("hello world" "abc"))
) ;let

(check ((wrapped-layout '()) 10) => '())

(check-report)
