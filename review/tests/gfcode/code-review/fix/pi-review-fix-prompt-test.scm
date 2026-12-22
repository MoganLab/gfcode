;; pi-review-fix-prompt
;; 为选中的问题生成修复要求和 JSON 数据。
;;
;; 语法
;; ----
;; (pi-review-fix-prompt selected)
;; (pi-review-fix-prompt selected :progress? progress?)
;;
;; 参数
;; ----
;; selected : 保留原编号的已选问题列表。
;; progress? : 可选布尔值，默认 #f；为 #t 时追加 FIX 进度上报协议。
;;
;; 返回值
;; ----
;; 修复提示词；空列表返回 #f。默认提示词与旧版完全一致；开启进度时仍保留逐项测试、独立 commit 和禁止改写历史要求。
(import (liii check)
  (liii json)
  (liii string)
  (gfcode code-review fix)
  (gfcode code-review parse)
) ;import
(check-set-mode! 'report-failed)
(check (pi-review-fix-prompt '()) => #f)
(check (pi-review-fix-prompt '() :progress? #t) => #f)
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
  (check-false (string-contains? p "[FIX:"))
) ;let*

(let* ((f (make-pi-review-finding "HIGH" "a" 5 "style" "fix bug" #f))
       (selected (list (cons 3 f) (cons 5 f) (cons 7 f)))
       (base (pi-review-fix-prompt selected))
       (explicit-default (pi-review-fix-prompt selected :progress? #f))
       (with-progress (pi-review-fix-prompt selected :progress? #t))
      ) ;
  (check explicit-default => base)
  (check-false (string-contains? base "[FIX:"))
  (for-each (lambda (s) (check-true (string-contains? with-progress s)))
    '("[FIX:" "START" "FIXED" "SKIPPED" "FAILED" "3, 5, 7"
      "可见回复正文" "独立提交"
      "验证通过后再追加" "一个问题一个 commit"
      "禁止改写提交历史" "--amend" "git rebase" "git reset"
      "commit hash")
  ) ;for-each
  (let ((json-start (string-index base #\{)))
    (check-true (string-contains? with-progress
                  (substring base json-start (string-length base))
                ) ;string-contains?
    ) ;check-true
  ) ;let
) ;let*

(check-report)
