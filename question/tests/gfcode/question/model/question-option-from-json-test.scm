;; question-option-from-json
;; 从 JSON/alist 构造并校验选项记录。
;;
;; 语法
;; ----
;; (question-option-from-json obj)
;;
;; 参数
;; ----
;; obj
;; :
;; alist
;; 含非空字符串 value 与 label 的对象。
;;
;; 返回值
;; ----
;; question-option?
;; 解析出的选项记录。

;; value
;; 或
;; label
;; 缺失、非字符串或为纯空白时抛出
;; misc-error；
;; description
;; 缺省或非字符串时为
;; #f。

(set! *load-path* (append (list "." ".." "../question") *load-path*))

(import (scheme base) (liii check) (liii json) (gfcode question model))

(check-set-mode! 'report-failed)

(let* ((o (question-option-from-json (string->json "{\"value\":\"a\",\"label\":\"A\"}"))
       ) ;o
       (o2 (question-option-from-json (string->json "{\"value\":\"b\",\"label\":\"B\",\"description\":\"desc\"}")
           ) ;question-option-from-json
       ) ;o2
      ) ;
  (check-true (question-option? o))
  (check (question-option-description o) => #f)
  (check (question-option-description o2) => "desc")
) ;let*
(check-catch 'no-catch (question-option-from-json '(("label" . "A"))))
(check-catch 'no-catch
  (question-option-from-json '(("value" . "  ") ("label" . "A")))
) ;check-catch
(check-catch 'no-catch
  (question-option-from-json '(("value" . "a") ("label" . 1)))
) ;check-catch

(check-report)
