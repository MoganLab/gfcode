;; question 工具卡片渲染
;; question 卡片标题显示题数与标签摘要，结果按 answers/cancelled 摘要展示，
;; 而非把 questions 参数与 details 打印成 S-expression。
;;
;; 语法
;; ----
;; (make-tool-card "question" args status [result])
;;
;; 参数
;; ----
;; args : list?
;; question 工具参数，含 questions 数组。
;;
;; 返回值
;; ----
;; component?
;; 工具调用卡片组件。

(import (scheme base)
  (liii check)
  (liii string)
  (liii tui)
  (liii pi code core extensions)
  (gfcode question questionnaire)
  (gfcode app interactive views tool-card)
) ;import

(check-set-mode! 'report-failed)

;; 注册 question 插件工具定义，使工具卡片读取插件自带的 render-call/render-result
(register-tool! (default-extension-registry) (questionnaire-definition))

(define (plain card w)
  (string-join (map strip-ansi (component-render card w)) "\n")
) ;define

(define two-args
  '(("questions"
     . #((("id" . "scope") ("prompt" . "Scope?") ("options" . #()))
         (("id" . "note")
          ("label" . "备注")
          ("prompt" . "Note?")
          ("options" . #()))
       ) ;#
    ))
) ;define

(define one-args
  '(("questions"
     . #((("id" . "scope") ("prompt" . "Scope?") ("options" . #())))))
) ;define

;; pending 卡片：标题显示 "question 2 questions (scope, 备注)"，不含 S-expression
(let* ((card (make-tool-card "question" two-args 'pending)) (text (plain card 80)))
  (check-true (string-contains? text "question 2 questions"))
  (check-true (string-contains? text "(scope, 备注)"))
  (check-false (string-contains? text "prompt"))
  (check-false (string-contains? text "options"))
) ;let*

;; 成功卡片：结果按 answers 摘要，选项答案显示 "✓ id: index. label"
(let* ((result '((content . #(((type . "text") (text . "scope: Local"))))
                 (isError . #f)
                 (details ("questions" . #())
                   ("answers"
                    . #((("id" . "scope")
                         ("value" . "local-only")
                         ("label" . "Local")
                         ("wasCustom" . #f)
                         ("index" . 1))
                      ) ;#
                   )
                   ("cancelled" . #f)))
       ) ;result
       (card (make-tool-card "question" one-args 'success result))
       (text (plain card 80))
      ) ;
  (check-true (string-contains? text "✓ scope: 1. Local"))
  (check-false (string-contains? text "local-only"))
) ;let*

;; 取消卡片：结果摘要显示 "Cancelled"，而非原始 "User cancelled..." 文本
(let* ((result '((content
                   . #(((type . "text")
                        (text . "User cancelled the questionnaire"))
                     ) ;#
                 )
                 (isError . #f)
                 (details ("questions" . #())
                   ("answers" . #())
                   ("cancelled" . #t)))
       ) ;result
       (card (make-tool-card "question" one-args 'success result))
       (text (plain card 80))
      ) ;
  (check-true (string-contains? text "Cancelled"))
  (check-false (string-contains? text "User cancelled"))
) ;let*

;; 无 details 的旧结果：降级显示原始文本，不报错
(let* ((args '(("questions"
                . #((("id" . "x") ("prompt" . "?") ("options" . #()))))))
       (card (make-tool-card "question" args 'success "legacy answer text"))
       (text (plain card 80))
      ) ;
  (check-true (string-contains? text "legacy answer text"))
) ;let*

(check-report)
