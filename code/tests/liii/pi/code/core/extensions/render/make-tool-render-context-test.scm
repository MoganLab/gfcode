;; make-tool-render-context
;; 构造工具渲染上下文记录，字段默认值与访问器行为。
;;
;; 语法
;; ----
;; (make-tool-render-context :args ... :tool-call-id ... ...)
;;
;; 参数
;; ----
;; 关键字参数对齐上游 ToolRenderContext；缺省时 state/invalidate 等为 #f，
;; cwd 为 "."，output-pad 为 1，show-images? 为 #t。
;;
;; 返回值
;; ----
;; tool-render-context
;; 新建的渲染上下文记录。

(import (scheme base) (liii check) (liii pi code core extensions render))

(check-set-mode! 'report-failed)

(let* ((invoked #f)
       (ctx (make-tool-render-context
              :args               '((q . 1))
              :tool-call-id       "call-1"
              :invalidate         (lambda () (set! invoked #t))
              :state              'st
              :cwd                "/tmp"
              :execution-started? #t
              :args-complete?     #t
              :is-partial?        #f
              :expanded?          #t
              :show-images?       #f
              :is-error?          #f
              :duration-ms        42
              :output-pad         2
            ) ;make-tool-render-context
       ) ;ctx
      ) ;
  (check-true (tool-render-context? ctx))
  (check (tool-render-context-args ctx) => '((q . 1)))
  (check (tool-render-context-tool-call-id ctx) => "call-1")
  ((tool-render-context-invalidate ctx))
  (check invoked => #t)
  (check (tool-render-context-state ctx) => 'st)
  (check (tool-render-context-cwd ctx) => "/tmp")
  (check (tool-render-context-execution-started? ctx) => #t)
  (check (tool-render-context-args-complete? ctx) => #t)
  (check (tool-render-context-is-partial? ctx) => #f)
  (check (tool-render-context-expanded? ctx) => #t)
  (check (tool-render-context-show-images? ctx) => #f)
  (check (tool-render-context-is-error? ctx) => #f)
  (check (tool-render-context-duration-ms ctx) => 42)
  (check (tool-render-context-output-pad ctx) => 2)
) ;let*

;; 缺省值
(let ((ctx (make-tool-render-context)))
  (check (tool-render-context-cwd ctx) => ".")
  (check (tool-render-context-output-pad ctx) => 1)
  (check (tool-render-context-show-images? ctx) => #t)
) ;let

(check-false (tool-render-context? 'not-a-record))

(check-report)
