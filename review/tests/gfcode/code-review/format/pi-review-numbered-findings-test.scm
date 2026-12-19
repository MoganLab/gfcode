;; pi-review-numbered-findings
;; 按严重程度稳定排序并编号。
;;
;; 语法
;; ----
;; (pi-review-numbered-findings findings)
;;
;; 参数
;; ----
;; findings : 解析后的问题列表。
;;
;; 返回值
;; ----
;; 从 1 开始的编号与问题的配对列表。
(import (liii check) (gfcode code-review parse) (gfcode code-review format))
(check-set-mode! 'report-failed)
(let* ((fs (map (lambda (s f) (make-pi-review-finding s f))
             '("INFO" "HIGH" "MEDIUM" "CRITICAL" "HIGH")
             '("a" "b" "c" "d" "e")
           ) ;map
       ) ;fs
       (items (pi-review-numbered-findings fs))
      ) ;
  (check (map car items) => '(1 2 3 4 5))
  (check (map pi-review-finding-file (map cdr items)) => '("d" "b" "e" "c" "a"))
) ;let*

(check-report)
