;; make-extension-tool-def
;; 创建扩展工具定义记录，含可选 render-call / render-result 字段。
;;
;; 语法
;; ----
;; (make-extension-tool-def name description parameters execute
;;   [:snippet s] [:guidelines g] [:default-active? b] [:execution-mode m]
;;   [:render-call proc] [:render-result proc])
;;
;; 参数
;; ----
;; render-call : procedure 或 #f，接收 (args theme context) 返回 extension-component。
;; render-result : procedure 或 #f，接收 (result options theme context) 返回 extension-component。
;;
;; 返回值
;; ----
;; extension-tool-def
;; 新建的工具定义记录；render-call/render-result 缺省为 #f，非法类型抛 type-error。

(import (scheme base)
  (liii check)
  (liii pi code core extensions tool-def)
) ;import

(check-set-mode! 'report-failed)

;; 缺省时 render-call / render-result 为 #f
(let ((tool (make-extension-tool-def "t" "d" '((type . "object")) (lambda (a c) 1))))
  (check-false (extension-tool-def-render-call tool))
  (check-false (extension-tool-def-render-result tool))
) ;let

;; 声明渲染器后可读取
(let* ((rc (lambda (args theme ctx) 'call-comp))
       (rr (lambda (result opts theme ctx) 'result-comp))
       (tool (make-extension-tool-def "t"
               "d"
               '((type . "object"))
               (lambda (a c) 1)
               :render-call rc
               :render-result rr
             ) ;make-extension-tool-def
       )
      ) ;
  (check (extension-tool-def-render-call tool) => rc)
  (check (extension-tool-def-render-result tool) => rr)
) ;let*

;; 非过程渲染器抛 type-error
(check-catch 'type-error
  (make-extension-tool-def "t" "d" '() (lambda (a c) 1) :render-call "nope")
) ;check-catch
(check-catch 'type-error
  (make-extension-tool-def "t" "d" '() (lambda (a c) 1) :render-result 42)
) ;check-catch

(check-report)
