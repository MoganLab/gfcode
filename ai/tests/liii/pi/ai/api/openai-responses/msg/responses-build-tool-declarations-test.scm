;; responses-build-tool-declarations
;; 返回按输入顺序排列的扁平 function 声明，保留参数 schema。
;;
;; 语法
;; ----
;; (responses-build-tool-declarations defs)
;;
;; 参数
;; ----
;; defs 是内部工具定义列表。
;;
;; 返回值
;; ----
;; 返回按输入顺序排列的扁平 function 声明，保留参数 schema。

(import (scheme base)
  (liii check)
  (liii pi ai api openai-responses msg)
  (liii pi ai tools definition)
) ;import

(check-set-mode! 'report-failed)

(let* ((params '(("type" . "object")))
       (tool (pi-tool-definition "read" "读取" params))
       (decl (car (responses-build-tool-declarations (list tool))))
      ) ;
  (check (cdr (assoc "parameters" decl)) => params)
  (check (assoc "function" decl) => #f)
) ;let*

(check-report)
