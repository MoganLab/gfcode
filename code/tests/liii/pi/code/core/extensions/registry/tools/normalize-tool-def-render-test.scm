;; normalize-tool-def
;; 将工具定义统一规范化为扩展工具定义记录，保留 render-call / render-result。
;;
;; 语法
;; ----
;; (normalize-tool-def def)
;;
;; 参数
;; ----
;; def : (or extension-tool-def alist)
;; 工具定义记录或字段 alist，可含 render-call / render-result 字段。
;;
;; 返回值
;; ----
;; extension-tool-def
;; 规范化后的工具定义记录；record 直接返回，alist 解析渲染器字段。

(import (scheme base)
  (liii check)
  (liii pi code core extensions registry tools)
  (liii pi code core extensions types)
) ;import

(check-set-mode! 'report-failed)

;; record 直接返回时保留渲染器
(let* ((rc (lambda (args theme ctx) 'c))
       (rr (lambda (result opts theme ctx) 'r))
       (tool (make-extension-tool-def "t"
               "d"
               '()
               (lambda (a c) 1)
               :render-call   rc
               :render-result rr
             ) ;make-extension-tool-def
       ) ;tool
       (norm (normalize-tool-def tool))
      ) ;
  (check (eq? norm tool) => #t)
  (check (extension-tool-def-render-call norm) => rc)
  (check (extension-tool-def-render-result norm) => rr)
) ;let*

;; alist 注册解析 render-call / render-result
(let* ((rc (lambda (args theme ctx) 'c2))
       (rr (lambda (result opts theme ctx) 'r2))
       (tool
         (normalize-tool-def
           (list (cons 'name "calc")
             (cons 'description "desc")
             (cons 'execute (lambda (a c) 1))
             (cons 'render-call rc)
             (cons 'render-result rr)
           ) ;list
         ) ;normalize-tool-def
       ) ;tool
      ) ;
  (check-true (extension-tool-def? tool))
  (check (extension-tool-def-render-call tool) => rc)
  (check (extension-tool-def-render-result tool) => rr)
) ;let*

;; alist 缺渲染器字段时为 #f
(let ((tool
        (normalize-tool-def
          (list (cons 'name "n") (cons 'description "d") (cons 'execute (lambda (a c) 1)))
        ) ;normalize-tool-def
      ) ;tool
     ) ;
  (check-false (extension-tool-def-render-call tool))
  (check-false (extension-tool-def-render-result tool))
) ;let

(check-report)
