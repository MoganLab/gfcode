;; question-render-call
;; question 工具调用渲染入口：委托 (gfcode question renderer) 的分段渲染。
;;
;; 语法
;; ----
;; (question-render-call args theme ctx)
;;
;; 参数
;; ----
;; args : alist 工具调用参数；theme/ctx 暂未使用，保留协议对齐。
;;
;; 返回值
;; ----
;; list of (style . text) 分段。

(set! *load-path* (append (list "." "..") *load-path*))

(import (scheme base)
  (liii check)
  (gfcode question questionnaire)
) ;import

(check-set-mode! 'report-failed)

(let ((segs (question-render-call (list (cons "questions" (vector))) #f #f)))
  (check (car (car segs)) => 'bold)
  (check (cdr (car segs)) => "question")
) ;let

(check-report)
