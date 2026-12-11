;; make-questionnaire-port
;; 构造等待前台应答的端口。
;;
;; 语法
;; ----
;; (make-questionnaire-port events)
;;
;; 参数
;; ----
;; events：worker 的事件通道。
;;
;; 返回值
;; ----
;; 接受题目和超时秒数的过程；超时返回 #f 并关闭回复通道。
(import (scheme base)
  (liii check)
  (liii go)
  (gfcode app interactive questionnaire)
) ;import
(check-set-mode! 'report-failed)
(let ((events (make-chan 2)))
  (check ((make-questionnaire-port events) #() 0.001) => #f)
  (let ((request (chan-recv! events 20 #f)) (end-event (chan-recv! events 20 #f)))
    (check (car request) => 'questionnaire)
    (check (chan-closed? (caddr request)) => #t)
    (check end-event => (list 'questionnaire_end (cadr request)))
  ) ;let
) ;let

(check-report)
