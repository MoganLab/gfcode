;; format-question-result-lines
;; question 工具结果的答案摘要（对齐 pi questionnaire.renderResult）。
;;
;; 语法
;; ----
;; (format-question-result-lines result)
;;
;; 参数
;; ----
;; result : any?
;; 工具返回结果，含 content 与 details(answers / cancelled)。
;;
;; 返回值
;; ----
;; list?
;; 答案摘要行列表；取消显示 "Cancelled"；缺 details 返回 #f 交文本降级。

(import (scheme base)
  (liii check)
  (liii json)
  (liii string)
  (gfcode app interactive question-renderer)
) ;import

(check-set-mode! 'report-failed)

;; 选项答案：显示 "✓ id: index. label"，cancelled/wasCustom 用 #t/#f
(check
  (format-question-result-lines '((content
                                    . #(((type . "text")
                                         (text . "scope: Local"))
                                      ) ;#
                                  )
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
  ) ;format-question-result-lines
  =>
  '("✓ scope: 1. Local")
) ;check

;; 自定义答案：无 index，直接显示 "✓ id: label"
(check
  (format-question-result-lines '((content
                                    . #(((type . "text") (text . "note: hello"))
                                      ) ;#
                                  )
                                  (isError . #f)
                                  (details ("questions" . #())
                                    ("answers"
                                     . #((("id" . "note")
                                          ("value" . "hello")
                                          ("label" . "hello")
                                          ("wasCustom" . #t))
                                       ) ;#
                                    )
                                    ("cancelled" . #f)))
  ) ;format-question-result-lines
  =>
  '("✓ note: hello")
) ;check

;; 多答案：每个答案一行
(check
  (format-question-result-lines '((content
                                    . #(((type . "text")
                                         (text . "a: 1. X\nb: Y"))
                                      ) ;#
                                  )
                                  (isError . #f)
                                  (details ("questions" . #())
                                    ("answers"
                                     . #((("id" . "a")
                                          ("label" . "X")
                                          ("wasCustom" . #f)
                                          ("index" . 1))
                                         (("id" . "b")
                                          ("label" . "Y")
                                          ("wasCustom" . #t))
                                       ) ;#
                                    )
                                    ("cancelled" . #f)))
  ) ;format-question-result-lines
  =>
  '("✓ a: 1. X" "✓ b: Y")
) ;check

;; 用户取消：显示 "Cancelled"
(check
  (format-question-result-lines '((content
                                    . #(((type . "text")
                                         (text
                                           . "User cancelled the questionnaire"))
                                      ) ;#
                                  )
                                  (isError . #f)
                                  (details ("questions" . #())
                                    ("answers" . #())
                                    ("cancelled" . #t)))
  ) ;format-question-result-lines
  =>
  '("Cancelled")
) ;check

;; 兼容 questionnaire 直接用符号 true/false 的 details
(check
  (format-question-result-lines '((content
                                    . #(((type . "text") (text . "cancelled"))))
                                  (isError . false)
                                  (details ("questions" . #())
                                    ("answers" . #())
                                    ("cancelled" . true)))
  ) ;format-question-result-lines
  =>
  '("Cancelled")
) ;check

;; 缺 details：返回 #f，交 format-tool-result-lines 文本降级
(check (format-question-result-lines "scope: Local") => #f)

;; details 为 #f：返回 #f，不抛异常
(check (format-question-result-lines '((content
                                         . #(((type . "text") (text . "x"))))
                                       (isError . #f)
                                       (details . #f))
       ) ;format-question-result-lines
  =>
  #f
) ;check

(check-report)
