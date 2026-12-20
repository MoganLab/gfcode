;; pi-review-markdown
;; 渲染问题统计和 Markdown 详情。
;;
;; 语法
;; ----
;; (pi-review-markdown numbered)
;;
;; 参数
;; ----
;; numbered : 编号与问题的配对列表。
;;
;; 返回值
;; ----
;; Markdown 字符串，空列表显示未发现问题。
(import (liii check)
  (liii string)
  (gfcode code-review parse)
  (gfcode code-review format)
) ;import
(check-set-mode! 'report-failed)
(check-true (string-contains? (pi-review-markdown '()) "未发现问题"))
(let ((md
        (pi-review-markdown (list (cons 7 (make-pi-review-finding "HIGH" "x" 2 "logic" "oops" "fix")))
        ) ;pi-review-markdown
      ) ;md
     ) ;
  (for-each (lambda (s) (check-true (string-contains? md s)))
    '("Critical: 0" "High: 1" "Medium: 0" "Info: 0" "## #7 High" "x:2" "logic"
      "oops" "fix")
  ) ;for-each
) ;let

(check-report)
