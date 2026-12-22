;; extension-tool-def-render-call
;; 读取工具定义中的调用渲染过程。
;;
;; 语法
;; ----
;; (extension-tool-def-render-call tool)
;;
;; 参数
;; ----
;; tool : extension-tool-def
;; 工具定义记录。
;;
;; 返回值
;; ----
;; any
;; render-call 过程或 #f。

(import (scheme base)
  (liii check)
  (liii pi code core extensions tool-def)
) ;import

(check-set-mode! 'report-failed)

;; 缺省为 #f
(let ((tool (make-extension-tool-def "t" "d" '() (lambda (a c) 1))))
  (check (extension-tool-def-render-call tool) => #f)
) ;let

;; 声明后返回原过程
(let* ((rc (lambda (args theme ctx) 'c))
       (tool (make-extension-tool-def "t" "d" '() (lambda (a c) 1) :render-call rc))
      ) ;
  (check (extension-tool-def-render-call tool) => rc)
) ;let*

(check-report)
