;; make-review-ok
;; 构造审查成功报告结果。
;;
;; 语法
;; ----
;; (make-review-ok report [present])
;; (make-review-ok findings [present])
;;
;; 参数
;; ----
;; report : string，已格式化的报告。
;; findings : list，未格式化的问题列表。
;; present : procedure | #f，接收原始报告或问题列表的可选展示回调。
;;
;; 返回值
;; ----
;; review-ok。首参不是字符串或列表，或 present 不是过程或 #f 时抛出 type-error。

(import (liii check) (liii pi code core extension-result))

(check-set-mode! 'report-failed)

(let ((r (make-review-ok "report-text")))
  (check-true (review-ok? r))
  (check (review-ok-report r) => "report-text")
) ;let

(check-catch 'type-error (make-review-ok 42))
(check-catch 'type-error (make-review-ok '(finding) #t))

(check-report)
