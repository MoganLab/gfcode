;; pi-review-fix-prompt
;; 为选中的问题生成修复要求和 JSON 数据。
;;
;; 语法
;; ----
;; (pi-review-fix-prompt selected)
;;
;; 参数
;; ----
;; selected : 保留原编号的已选问题列表。
;;
;; 返回值
;; ----
;; 修复提示词；空列表返回 #f。
(import (liii check)
  (liii json)
  (liii string)
  (gfcode code-review fix)
  (gfcode code-review parse)
) ;import
(check-set-mode! 'report-failed)
(check (pi-review-fix-prompt '()) => #f)
(let* ((f (make-pi-review-finding "HIGH" "a" 5 "style" "a\"b" "ok"))
       (p (pi-review-fix-prompt (list (cons 3 f))))
       (data (string->json (substring p (string-index p #\{) (string-length p))))
       (fs (json-ref data "findings"))
      ) ;
  (check (vector-length fs) => 1)
  (check (json-ref (vector-ref fs 0) "id") => 3)
  (check (json-ref (vector-ref fs 0) "message") => "a\"b")
  (for-each (lambda (s) (check-true (string-contains? p s)))
    '("验证通过后再追加" "一个问题一个 commit"
      "禁止改写提交历史" "--amend" "git rebase" "git reset"
      "commit hash")
  ) ;for-each
) ;let*

(check-report)
