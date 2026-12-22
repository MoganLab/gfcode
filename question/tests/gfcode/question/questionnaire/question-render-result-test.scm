;; question-render-result
;; question 工具结果渲染入口：委托 (gfcode question renderer) 的摘要渲染。
;;
;; 语法
;; ----
;; (question-render-result result options theme ctx)
;;
;; 参数
;; ----
;; result : 工具结果；options/theme/ctx 暂未使用，保留协议对齐。
;;
;; 返回值
;; ----
;; (listof string) 或 #f。

(set! *load-path* (append (list "." "..") *load-path*))

(import (scheme base) (liii check) (gfcode question questionnaire))

(check-set-mode! 'report-failed)

(let ((lines
        (question-render-result
          (list (cons 'details (list (cons "answers" #()) (cons "cancelled" 'true))))
          #f
          #f
          #f
        ) ;question-render-result
      ) ;lines
     ) ;
  (check lines => '("Cancelled"))
) ;let

(check (question-render-result (list (cons 'content #())) #f #f #f) => #f)

(check-report)
