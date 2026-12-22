;; format-question-result-lines
;; 渲染 question 工具结果的答案摘要行。
;;
;; 语法
;; ----
;; (format-question-result-lines result)
;;
;; 参数
;; ----
;; result : 工具结果（含 content 与 details.answers / details.cancelled）
;;
;; 返回值
;; ----
;; (listof string) 或 #f
;; 取消显示 "Cancelled"；否则每行一项答案；缺 details 返回 #f。

(set! *load-path* (append (list "." "..") *load-path*))

(import (scheme base) (liii check) (liii json) (gfcode question renderer))

(check-set-mode! 'report-failed)

;; 选项答案与自定义答案
(let* ((result
         (list (cons 'content #(((type . "text") (text . "ok"))))
           (cons 'isError #f)
           (cons 'details
             (list (cons "questions" #())
               (cons "answers"
                 #((("id" . "scope")
                    ("value" . "full")
                    ("label" . "full")
                    ("wasCustom" . false)
                    ("index" . 1))
                   (("id" . "note")
                    ("value" . "hi")
                    ("label" . "hi")
                    ("wasCustom" . true))
                 ) ;#
               ) ;cons
               (cons "cancelled" 'false)
             ) ;list
           ) ;cons
         ) ;list
       ) ;result
       (lines (format-question-result-lines result))
      ) ;
  (check (car lines) => "✓ scope: 1. full")
  (check (cadr lines) => "✓ note: hi")
) ;let*

;; 取消：显示 Cancelled
(let* ((result
         (list (cons 'content #(((type . "text") (text . "c"))))
           (cons 'details (list (cons "answers" #()) (cons "cancelled" 'true)))
         ) ;list
       ) ;result
       (lines (format-question-result-lines result))
      ) ;
  (check lines => '("Cancelled"))
) ;let*

;; 缺 details 返回 #f
(check (format-question-result-lines (list (cons 'content #()))) => #f)

(check-report)
