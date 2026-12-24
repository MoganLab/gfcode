;; %pi-app-highlight-submit-view
;; 返回工具卡片当前可提交高亮请求的 live highlight view，否则返回 #f；
;; 与 dirty 标记判定和 %pi-app-pump-highlight! 投递共用同一资格不变量。
;;
;; 语法
;; ----
;; (%pi-app-highlight-submit-view card)
;;
;; 参数
;; ----
;; card：工具卡片对象（%pi-app-tool-cards 关联列表中的 cdr）。
;;
;; 返回值
;; ------
;; live view 存在、highlight 状态为 pending 且 requested 与 revision 不等时
;; 返回该 view 对象本身；其余情况（含非 pending、已提交、无 diff）返回 #f。
;; dirty 为 #t 时扫描卡片必存在该 helper 非 #f 的卡；完整扫描投递后均返回 #f。

(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive app-diff)
  (gfcode app interactive app-highlight)
  (gfcode app interactive state)
  (only (gfcode app interactive views tool-card) %tool-card-live-view)
) ;import

(check-set-mode! 'report-failed)

(define app
  (make-pi-app
    :terminal     (make-virtual-terminal 80 24)
    :handler      (lambda args #f)
    :bash-handler (lambda args #f)
  ) ;make-pi-app
) ;define

(define (emit . events)
  (for-each (lambda (ev) (chan-send! (pi-app-event-chan app) ev 100)) events)
  (pi-app-poll-events! app)
) ;define

(define (card-of id)
  (let ((entry (assoc id (%pi-app-tool-cards app))))
    (and entry (cdr entry))
  ) ;let
) ;define

(define jobs (%pi-app-display-jobs app))

(emit '(run_started 1)
  '(tool_execution_start "w1" "write" (("path" . "a.scm")))
  '(tool_execution_end "w1" "write" (("path" . "a.scm")) #f "Saved")
  '(tool_execution_start "r1" "read" (("path" . "b.scm")))
  '(tool_execution_end "r1" "read" (("path" . "b.scm")) #f "Saved")
  '(diff_result 1 "r1" "b.scm" "+read\n" 1 0 1)
) ;emit

(check-false (%pi-app-highlight-submit-view (card-of "w1")))
(check-false (%pi-app-highlight-submit-view (card-of "r1")))
(check-false (%pi-app-highlight-dirty? app))

(do ((i 0 (+ i 1)))
  ((= i 16))
  (chan-try-send! jobs i)
) ;do
(emit '(diff_result 1 "w1" "a.scm" "+line\n" 1 0 1))

(let ((view (%pi-app-highlight-submit-view (card-of "w1"))))
  (check-true (and view #t))
  (check-true (eq? view (%tool-card-live-view (card-of "w1"))))
) ;let
(check-true (%pi-app-highlight-dirty? app))

(%pi-app-pump-highlight! app)
(check-true (%pi-app-highlight-dirty? app))
(check-true (and (%pi-app-highlight-submit-view (card-of "w1")) #t))

(do ((i 0 (+ i 1)))
  ((= i 16))
  (chan-try-recv! jobs #f)
) ;do
(%pi-app-pump-highlight! app)
(check-false (%pi-app-highlight-dirty? app))
(check-false (%pi-app-highlight-submit-view (card-of "w1")))
(check-false (%pi-app-highlight-submit-view (card-of "r1")))

(check-report)
