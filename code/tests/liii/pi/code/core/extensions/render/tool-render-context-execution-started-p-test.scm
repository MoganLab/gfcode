;; tool-render-context-execution-started?
;; 读取是否已开始执行标记。
;;
;; 语法
;; ----
;; (tool-render-context-execution-started? ...)
;;
;; 参数
;; ----
;; ctx : tool-render-context
;; 渲染上下文。
;;
;; 返回值
;; ----
;; #t/#f

(import (scheme base) (liii check) (liii pi code core extensions render))

(check-set-mode! 'report-failed)

(check (tool-render-context-execution-started? (make-tool-render-context :execution-started? #t)
       ) ;tool-render-context-execution-started?
  =>
  #t
) ;check

(check-report)
