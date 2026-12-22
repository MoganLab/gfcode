;; format-question-call-segments
;; question 工具调用的着色分段（对齐 pi questionnaire.renderCall）。
;;
;; 语法
;; ----
;; (format-question-call-segments args)
;;
;; 参数
;; ----
;; args : list?
;; question 工具参数，含 questions 数组。
;;
;; 返回值
;; ----
;; list?
;; 着色分段列表：粗体 "question" + muted 题数 [+ muted (标签列表)]。

(import (scheme base)
  (liii check)
  (liii json)
  (gfcode app interactive question-renderer)
) ;import

(check-set-mode! 'report-failed)

;; 单题无 label：标签回退到问题 id
(check (format-question-call-segments '(("questions"
                                         . #((("id" . "scope")
                                              ("prompt" . "Scope?")
                                              ("options" . #()))
                                           ) ;#
                                        ))
       ) ;format-question-call-segments
  =>
  '((bold . "question") (muted . " 1 question") (muted . " (scope)"))
) ;check

;; 单题带 label：题数后附 (label)，标签优先取 label
(check (format-question-call-segments '(("questions"
                                         . #((("id" . "scope")
                                              ("label" . "范围")
                                              ("prompt" . "Scope?")
                                              ("options" . #()))
                                           ) ;#
                                        ))
       ) ;format-question-call-segments
  =>
  '((bold . "question") (muted . " 1 question") (muted . " (范围)"))
) ;check

;; 多题：题数用复数 "questions"，标签用逗号连接，label 缺失回退到 id
(check (format-question-call-segments '(("questions"
                                         . #((("id" . "scope")
                                              ("prompt" . "Scope?")
                                              ("options" . #()))
                                             (("id" . "note")
                                              ("label" . "备注")
                                              ("prompt" . "Note?")
                                              ("options" . #()))
                                           ) ;#
                                        ))
       ) ;format-question-call-segments
  =>
  '((bold . "question") (muted . " 2 questions") (muted . " (scope, 备注)"))
) ;check

;; 缺 questions 参数：题数回退为 0，不报错
(check (format-question-call-segments '())
  =>
  '((bold . "question") (muted . " 0 questions"))
) ;check

;; questions 非 vector 同样回退为 0
(check (format-question-call-segments '(("questions" . "oops")))
  =>
  '((bold . "question") (muted . " 0 questions"))
) ;check

(check-report)
