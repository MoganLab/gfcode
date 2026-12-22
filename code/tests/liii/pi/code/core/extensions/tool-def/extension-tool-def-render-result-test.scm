;; extension-tool-def-render-result
;; 读取工具定义中的结果渲染过程。
;;
;; 语法
;; ----
;; (extension-tool-def-render-result tool)
;;
;; 参数
;; ----
;; tool : extension-tool-def
;; 工具定义记录。
;;
;; 返回值
;; ----
;; any
;; render-result 过程或 #f。

(import (scheme base)
  (liii check)
  (liii pi code core extensions tool-def)
) ;import

(check-set-mode! 'report-failed)

;; 缺省为 #f
(let ((tool (make-extension-tool-def "t" "d" '() (lambda (a c) 1))))
  (check (extension-tool-def-render-result tool) => #f)
) ;let

;; 声明后返回原过程
(let* ((rr (lambda (result opts theme ctx) 'r))
       (tool (make-extension-tool-def "t" "d" '() (lambda (a c) 1) :render-result rr))
      ) ;
  (check (extension-tool-def-render-result tool) => rr)
) ;let*

(check-report)
