;; tool-render-result-options-expanded?
;; 读取结果是否已展开标记。
;;
;; 语法
;; ----
;; (tool-render-result-options-expanded? ...)
;;
;; 参数
;; ----
;; opts : tool-render-result-options
;; 渲染选项。
;;
;; 返回值
;; ----
;; #t/#f

(import (scheme base) (liii check) (liii pi code core extensions render))

(check-set-mode! 'report-failed)

(check (tool-render-result-options-expanded? (make-tool-render-result-options :expanded? #t)
       ) ;tool-render-result-options-expanded?
  =>
  #t
) ;check

(check-report)
