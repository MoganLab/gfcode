;; make-questionnaire-component 自定义输入与光标
;; 验证插件问卷组件的自定义文本输入分支与光标位置协议。
;;
;; 语法
;; ----
;; (make-questionnaire-component qs done)
;;
;; 参数
;; ----
;; qs：规范化题目向量；done：完成回调。
;;
;; 返回值
;; ----
;; 选中 Type something 并输入文本后，done 收到自定义字符串向量；
;; cursor-position 在打开输入框时返回反显光标坐标。

(import (scheme base)
  (liii check)
  (liii json)
  (liii string)
  (liii tui component)
  (liii pi code core extensions)
  (gfcode question interactive)
) ;import
(check-set-mode! 'report-failed)

;; allowOther 默认 #t：只有 1 个选项时，下移一次到 "Type something"

(define qs
  (vector
    (list (cons "id" "note")
      (cons "prompt" "Note?")
      (cons "label" "备注")
      (cons "options" (vector (list (cons "value" "a") (cons "label" "A"))))
    ) ;list
  ) ;vector
) ;define

(define received #f)

(define (done v)
  (set! received v)
) ;define

(define comp (make-questionnaire-component qs done))

;; 下移选中自定义输入项，回车打开编辑框

(define handle-input (extension-component-handle-input comp))
(handle-input 'down)
(handle-input 'enter)
;; 输入字符
(handle-input #\h)
(handle-input #\i)
;; 打开输入框后光标位置应非默认 '(0 0) 或仍落在合法坐标

(define cp ((extension-component-cursor-position comp) 80))
(check-true (and (pair? cp) (number? (car cp)) (number? (cadr cp))))
(handle-input 'enter)
(check (vector? received) => #t)
(check (vector-ref received 0) => "hi")

(check-report)
