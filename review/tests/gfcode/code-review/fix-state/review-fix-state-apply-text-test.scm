;; review-fix-state-apply-text
;; 从一段可见助手正文解析并按顺序应用全部进度标记。
;;
;; 语法
;; ----
;; (review-fix-state-apply-text state text)
;;
;; 参数
;; ----
;; state : review-fix-state?
;; 当前批次状态（非该类型抛 type-error）。
;;
;; text : string
;; 当前批次可见助手正文（非字符串抛 type-error）。
;;
;; 返回值
;; ----
;; review-fix-state?
;; 依次应用文本中所有合法标记后的新状态；重复标记幂等，
;; 未知编号与非法标记忽略，自然语言不会推断为成功。

(import (scheme base)
  (liii check)
  (gfcode code-review fix-state)
  (gfcode code-review parse)
  (gfcode view todo-item)
) ;import
(check-set-mode! 'report-failed)

(define (f m)
  (make-pi-review-finding "HIGH" "a.scm" 1 "bug" m #f)
) ;define

(define s0
  (make-review-fix-state (list (cons 1 (f "1")) (cons 3 (f "3")) (cons 5 (f "5")) (cons 7 (f "7")))
  ) ;make-review-fix-state
) ;define

(define (statuses st)
  (map (lambda (e) (todo-item-status (review-fix-entry-todo e)))
    (review-fix-state-items st)
  ) ;map
) ;define

(check (statuses (review-fix-state-apply-text s0 ""))
  =>
  '(pending pending pending pending)
) ;check

(check (statuses (review-fix-state-apply-text s0
                   "[FIX:3:START] [FIX:1:FIXED] [FIX:3:FIXED] [FIX:5:SKIPPED] [FIX:99:FIXED] [FIX:7:UNKNOWN] [FIX-DONE:7]"
                 ) ;review-fix-state-apply-text
       ) ;statuses
  =>
  '(done done skipped pending)
) ;check

(check (statuses (review-fix-state-apply-text s0 "已全部修复完成。Fixed #3. [DONE:3]")
       ) ;statuses
  =>
  '(pending pending pending pending)
) ;check

(define dup
  (review-fix-state-apply-text s0
    "[FIX:1:START] [FIX:1:START] [FIX:1:FIXED] [FIX:1:FIXED]"
  ) ;review-fix-state-apply-text
) ;define
(check (statuses dup) => '(done pending pending pending))
(check (review-fix-state-fixed-count dup) => 1)

(check (statuses (review-fix-state-apply-text s0 "[FIX:1:FIXED] [FIX:1:SKIPPED]"))
  =>
  '(skipped pending pending pending)
) ;check
(check (statuses (review-fix-state-apply-text s0 "[FIX:3:FAILED] [FIX:3:FIXED]"))
  =>
  '(pending done pending pending)
) ;check

(check (review-fix-state-apply-text s0 "") => s0)
(check-catch 'type-error (review-fix-state-apply-text s0 #f))

(check-report)
