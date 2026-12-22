;; questions-from-args
;; 从工具参数构造完整题目记录向量并校验唯一性。
;;
;; 语法
;; ----
;; (questions-from-args args)
;;
;; 参数
;; ----
;; args
;; :
;; alist
;; 含 questions 数组的工具参数。
;;
;; 返回值
;; ----
;; vector?
;; 非空且 id 互不重复的 question? 向量。

;; questions
;; 缺失、非向量、为空、题目
;; id
;; 重复或任一题非法时抛出
;; misc-error。

(set! *load-path* (append (list "." ".." "../question") *load-path*))

(import (scheme base) (liii check) (liii json) (gfcode question model))

(check-set-mode! 'report-failed)

(let ((qs (questions-from-args (string->json "{\"questions\":[{\"id\":\"a\",\"prompt\":\"A?\",\"options\":[{\"value\":\"1\",\"label\":\"One\"}]},{\"id\":\"b\",\"prompt\":\"B?\",\"options\":[]}] }"
                               ) ;string->json
          ) ;questions-from-args
      ) ;qs
     ) ;
  (check (= (vector-length qs) 2) => #t)
  (check (question-label (vector-ref qs 0)) => "Q1")
  (check (question-label (vector-ref qs 1)) => "Q2")
) ;let
(check-catch 'no-catch (questions-from-args '()))
(check-catch 'no-catch (questions-from-args '(("questions" . #()))))
(check-catch 'no-catch (questions-from-args '(("questions" . "x"))))
(check-catch 'no-catch
  (questions-from-args (string->json "{\"questions\":[{\"id\":\"x\",\"prompt\":\"?\",\"options\":[]},{\"id\":\"x\",\"prompt\":\"?\",\"options\":[]}] }"
                       ) ;string->json
  ) ;questions-from-args
) ;check-catch

(check-report)
