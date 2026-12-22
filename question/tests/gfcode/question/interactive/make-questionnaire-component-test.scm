;; make-questionnaire-component
;; 构造交互问卷的 extension-component。
;;
;; 语法
;; ----
;; (make-questionnaire-component qs done)
;;
;; 参数
;; ----
;; qs : vector of normalized question alists
;; 规范化题目向量。
;; done : procedure
;; 完成回调，接收答案向量或 #f。
;;
;; 返回值
;; ----
;; extension-component
;; 带 render / handle-input / cursor-position 的组件记录。

(set! *load-path* (append (list "." "..") *load-path*))

(import (scheme base)
  (liii check)
  (liii json)
  (liii string)
  (liii pi code core extensions)
  (gfcode question interactive)
) ;import

(check-set-mode! 'report-failed)

(define qs
  (vector
    (list (cons "id" "scope")
      (cons "prompt" "Pick scope")
      (cons "label" "Q1")
      (cons "allowOther" 'false)
      (cons "options"
        (vector (list (cons "value" "full") (cons "label" "full") (cons "description" "d"))
          (list (cons "value" "core") (cons "label" "core"))
        ) ;vector
      ) ;cons
    ) ;list
  ) ;vector
) ;define

(define comp #f)

(define received #f)

(define (done v)
  (set! received v)
) ;define

(set! comp (make-questionnaire-component qs done))
(check-true (extension-component? comp))
(check-true (procedure? (extension-component-render comp)))
(check-true (procedure? (extension-component-handle-input comp)))
(check-true (procedure? (extension-component-cursor-position comp)))

;; render 在宽度 60 下产出多行
(let ((lines ((extension-component-render comp) 60)))
  (check-true (and (list? lines) (positive? (length lines))))
  (check-true (string-contains? (car lines) "─"))
) ;let

;; 选中第 0 项并回车 → done 收到 #(0)
((extension-component-handle-input comp) 'down)
((extension-component-handle-input comp) 'up)
((extension-component-handle-input comp) 'enter)
(check received => #(0))

;; 重建后 Esc 取消 → done 收到 #f
(set! comp (make-questionnaire-component qs done))
(set! received #f)
((extension-component-handle-input comp) 'escape)
(check received => #f)

(check-report)
