;; tool-render-result-options-is-partial?
;; 读取结果是否为增量分片标记。
;;
;; 语法
;; ----
;; (tool-render-result-options-is-partial? ...)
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

(check (tool-render-result-options-is-partial? (make-tool-render-result-options :is-partial? #t)
       ) ;tool-render-result-options-is-partial?
  =>
  #t
) ;check

(check-report)
