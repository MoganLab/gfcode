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
;; 返回仅接收题目向量的过程。等待前台回复，主动取消返回 #f，并关闭回复通道。
(import (scheme base)
  (liii check)
  (liii go)
  (gfcode app interactive questionnaire)
) ;import
(check-set-mode! 'report-failed)

(define (ask events done)
  (chan-send! done (list ((make-questionnaire-port events) #())))
) ;define

(for-each
  (lambda (answer)
    (let ((events (make-chan 2)) (done (make-chan 1)))
      (go-call ask events done)
      (let ((request (chan-recv! events 5000 #f)))
        (check (and request (car request)) => 'questionnaire)
        (when request
          (let ((id (cadr request)) (reply (caddr request)))
            (check (chan-recv! done 20 'pending) => 'pending)
            (chan-send! reply (list id answer))
            (check (chan-recv! done 5000 #f) => (list answer))
            (check (chan-closed? reply) => #t)
            (check (chan-recv! events 5000 #f) => (list 'questionnaire_end id))
          ) ;let
        ) ;when
      ) ;let
    ) ;let
  ) ;lambda
  '(#(0) #f)
) ;for-each

(check-report)
