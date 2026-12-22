;; format-question-call-segments
;; 渲染 question 工具调用的标题分段。
;;
;; 语法
;; ----
;; (format-question-call-segments args)
;;
;; 参数
;; ----
;; args : alist
;; 工具调用参数，含 questions 数组。
;;
;; 返回值
;; ----
;; list of (style . text)
;; 粗体 "question" + muted 题数 + muted (标签列表)。

(set! *load-path* (append (list "." "..") *load-path*))

(import (scheme base) (liii check) (liii json) (gfcode question renderer))

(check-set-mode! 'report-failed)

;; 单题无标签：标题 + 题数（单数 question）
(let* ((args
         (list
           (cons "questions"
             (vector (list (cons "id" "scope") (cons "prompt" "Scope?") (cons "options" (vector)))
             ) ;vector
           ) ;cons
         ) ;list
       ) ;args
       (segs (format-question-call-segments args))
      ) ;
  (check (car (car segs)) => 'bold)
  (check (cdr (car segs)) => "question")
  (check (cadr segs) => (cons 'muted " 1 question"))
) ;let*

;; 多题带标签：含 (标签列表)
(let* ((args
         (list
           (cons "questions"
             (vector (list (cons "id" "scope")
                       (cons "prompt" "Scope?")
                       (cons "label" "范围")
                       (cons "options" (vector))
                     ) ;list
               (list (cons "id" "note")
                 (cons "prompt" "Note?")
                 (cons "label" "备注")
                 (cons "options" (vector))
               ) ;list
             ) ;vector
           ) ;cons
         ) ;list
       ) ;args
       (segs (format-question-call-segments args))
      ) ;
  (check (cadr segs) => (cons 'muted " 2 questions"))
  (check (caddr segs) => (cons 'muted " (范围, 备注)"))
) ;let*

;; 缺省 questions / 空：回退为 0 question
(let ((segs (format-question-call-segments '())))
  (check (cadr segs) => (cons 'muted " 0 questions"))
) ;let

(check-report)
