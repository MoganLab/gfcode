;; extension-ui-state-status-values
;; 按插入顺序返回 Status 字符串列表，供渲染层组合底部页脚区。
;;
;; 语法
;; ----
;; (extension-ui-state-status-values state)
;;
;; 参数
;; ----
;; state : extension-ui-state?
;;
;; 返回值
;; ----
;; list Status 字符串列表，按插入顺序排列。

(import (scheme base)
  (liii check)
  (liii go)
  (gfcode app interactive extension-ui-state)
) ;import
(check-set-mode! 'report-failed)

;; 空状态返回空
(let* ((answers (make-chan 1)) (state (make-extension-ui-state answers)))
  (check (extension-ui-state-status-values state) => '())
) ;let*

;; 只返回 Status，不含 Widget
(let* ((answers (make-chan 1)) (state (make-extension-ui-state answers)))
  (extension-ui-state-set! state 'status "a" "A")
  (extension-ui-state-set! state 'widget "w" '("W") '((placement . aboveEditor)))
  (extension-ui-state-set! state 'status "b" "B")
  (check (extension-ui-state-status-values state) => '("A" "B"))
) ;let*

(check-report)
