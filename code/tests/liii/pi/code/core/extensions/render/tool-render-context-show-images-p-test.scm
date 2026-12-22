;; tool-render-context-show-images?
;; 读取是否展示图片标记，缺省为 #t。
;;
;; 语法
;; ----
;; (tool-render-context-show-images? ...)
;;
;; 参数
;; ----
;; ctx : tool-render-context
;; 渲染上下文。
;;
;; 返回值
;; ----
;; #t/#f

(import (scheme base)
  (liii check)
  (liii pi code core extensions render)
) ;import

(check-set-mode! 'report-failed)

(check (tool-render-context-show-images? (make-tool-render-context)) => #t)

(check-report)
