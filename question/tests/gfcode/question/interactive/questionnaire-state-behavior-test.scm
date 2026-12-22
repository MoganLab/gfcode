;; questionnaire-state 多题导航与状态恢复
;; 验证基于私有 <questionnaire-state> 的多题标签切换、提交约束、
;; 自定义编辑往返以及答案位置恢复行为。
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
;; 多题未完成时提交页 Enter 不触发 done；Tab/左右键在题目页与提交页间导航；
;; 切回已答题时选项光标恢复到原答案；编辑器内 Esc 返回选项模式且不取消问卷。

(set! *load-path* (append (list "." "..") *load-path*))

(import (scheme base)
  (liii check)
  (liii string)
  (liii pi code core extensions)
  (gfcode question interactive)
) ;import

(check-set-mode! 'report-failed)

(define (rendered-text comp)
  (let loop
    ((ls ((extension-component-render comp) 120)) (acc ""))
    (if (null? ls) acc (loop (cdr ls) (string-append acc "\n" (car ls))))
  ) ;let
) ;define

(define (make-two-question-vector allow-second-other?)
  (vector
    (list (cons "id" "first")
      (cons "prompt" "First prompt")
      (cons "label" "范围")
      (cons "allowOther" #f)
      (cons "options"
        (vector (list (cons "value" "a") (cons "label" "Alpha"))
          (list (cons "value" "b") (cons "label" "Beta"))
        ) ;vector
      ) ;cons
    ) ;list
    (list (cons "id" "second")
      (cons "prompt" "Second prompt")
      (cons "label" "细节")
      (cons "allowOther" allow-second-other?)
      (cons "options" (vector (list (cons "value" "x") (cons "label" "Xray"))))
    ) ;list
  ) ;vector
) ;define

;; 1. 多题未完成时可跳到提交页，但 Enter 不能提交；Tab 循环导航，Esc 非编辑态取消
(let ((received 'untouched))
  (define comp
    (make-questionnaire-component (make-two-question-vector #t)
      (lambda (v) (set! received v))
    ) ;make-questionnaire-component
  ) ;define
  (define h (extension-component-handle-input comp))
  (check-true (string-contains? (rendered-text comp) "First prompt"))
  (h 'right)
  (check-true (string-contains? (rendered-text comp) "Second prompt"))
  (h 'right)
  (check-true (string-contains? (rendered-text comp) "Ready to submit"))
  (check-true (string-contains? (rendered-text comp) "Unanswered"))
  (h 'enter)
  (check received => 'untouched)
  (h 'tab)
  (check-true (string-contains? (rendered-text comp) "First prompt"))
  (h 'left)
  (check-true (string-contains? (rendered-text comp) "First prompt"))
  (h 'escape)
  (check received => #f)
) ;let

;; 2. 选项作答与自定义答案的保存、切回光标恢复、提交汇总
(let ((received 'untouched))
  (define comp
    (make-questionnaire-component (make-two-question-vector #t)
      (lambda (v) (set! received v))
    ) ;make-questionnaire-component
  ) ;define
  (define h (extension-component-handle-input comp))
  ;; 第一题下移选择 Beta，自动进入第二题
  (h 'down)
  (h 'enter)
  (check-true (string-contains? (rendered-text comp) "Second prompt"))
  ;; 切回第一题，光标应恢复到已选的第二项（索引 1）
  (h 'left)
  (let ((text (rendered-text comp)))
    (check-true (string-contains? text "> 2. Beta"))
  ) ;let
  ;; 再切到第二题，选择自定义输入，输入前后带空白的文本，保存后应 trim
  (h 'right)
  (h 'down)
  (h 'enter)
  (check-true (string-contains? (rendered-text comp) "Your answer:"))
  ;; 纯空白答案 Enter 不保存，停留在当前题且不触发 done
  (h #\space)
  (h 'enter)
  (check received => 'untouched)
  (for-each h (list #\space #\h #\i #\space))
  (h 'enter)
  ;; 第二题完成后进入提交页
  (check-true (string-contains? (rendered-text comp) "Ready to submit"))
  (let ((text (rendered-text comp)))
    (check-false (string-contains? text "Unanswered"))
    (check-true (string-contains? text "Beta"))
    (check-true (string-contains? text "(wrote) hi"))
  ) ;let
  (h 'enter)
  (check received => #(1 "hi"))
) ;let

;; 3. 编辑器内 Esc 返回选项模式（有选项时），不触发取消；自定义位置在切回后恢复
(let ((received 'untouched))
  (define qs (make-two-question-vector #t))
  (vector-set! qs
    0
    (list (cons "id" "first")
      (cons "prompt" "First prompt")
      (cons "label" "范围")
      (cons "allowOther" #t)
      (cons "options"
        (vector (list (cons "value" "a") (cons "label" "Alpha"))
          (list (cons "value" "b") (cons "label" "Beta"))
        ) ;vector
      ) ;cons
    ) ;list
  ) ;vector-set!
  (define comp (make-questionnaire-component qs (lambda (v) (set! received v))))
  (define h (extension-component-handle-input comp))
  (h 'down)
  (h 'down)
  (h 'enter)
  (check-true (string-contains? (rendered-text comp) "Your answer:"))
  (h #\o)
  (h 'escape)
  (check received => 'untouched)
  (check-false (string-contains? (rendered-text comp) "Your answer:"))
  (h 'enter)
  (h #\y)
  (h 'enter)
  (check received => 'untouched)
  (check-true (string-contains? (rendered-text comp) "Second prompt"))
  (h 'left)
  (h 'enter)
  (check-true (string-contains? (rendered-text comp) "Your answer:"))
  (h 'ctrl-c)
  (check received => #f)
) ;let

;; 4. 无选项且单题开启 allowOther 时，编辑器内 Esc 直接取消（与原有 can-back? 规则一致）
(let ((received 'untouched))
  (define comp
    (make-questionnaire-component (vector (list (cons "id" "only") (cons "prompt" "Only?") (cons "options" #())))
      (lambda (v) (set! received v))
    ) ;make-questionnaire-component
  ) ;define
  (define h (extension-component-handle-input comp))
  (h 'enter)
  (check-true (string-contains? (rendered-text comp) "Your answer:"))
  (h 'escape)
  (check received => #f)
) ;let

(check-report)
