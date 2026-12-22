;; abnormal-stop
;; 规划态仅在 stopReason 为 "stop" 且未中止时接受计划；length、error、
;; aborted 或已置位的中止信号均保留原规划状态，不写 --path、不预览也不执行。

;; 语法
;; ----
;; (make-plan-session ctx #t auto #f)

;; 参数
;; ----
;; auto : boolean，#f 为手动规划态，#t 为自动规划态。

;; 返回值
;; ----
;; procedure，事件处理过程。

(import (scheme base)
  (liii check)
  (liii go)
  (only (liii path) path path-temp-dir path-join path->string path-exists?)
  (liii uuid)
  (liii pi ai abort)
  (liii pi ai message)
  (liii pi code core extensions)
  (gfcode plan-mode lifecycle)
) ;import
(check-set-mode! 'report-failed)

(define (check-abnormal-stops auto)
  (let* ((out-file (path->string (path-join (path-temp-dir) (uuid4))))
         (active '("edit" "read"))
         (previews 0)
         (executed 0)
         (extra
           (list (cons 'branch-entries (lambda () '()))
             (cons 'get-active-tools (lambda () active))
             (cons 'set-active-tools! (lambda (names) (set! active names)))
             (cons 'append-state! (lambda args #t))
             (cons 'send-message!
               (lambda (type . rest)
                 (when (equal? type "plan-mode-execute")
                   (set! executed (+ executed 1))
                 ) ;when
               ) ;lambda
             ) ;cons
             (cons 'send-user-message! (lambda args #t))
             (cons 'ui
               (lambda (key . args)
                 (case key
                  ((preview) (set! previews (+ previews 1)) #t)
                  ((custom) #(0))
                  (else #f)
                 ) ;case
               ) ;lambda
             ) ;cons
           ) ;list
         ) ;extra
         (handler (make-plan-session (make-extension-context :extra extra) #t auto out-file)
         ) ;handler
        ) ;
    (for-each
      (lambda (reason)
        (let ((msg (pi-assistant-message (list (pi-text-block "Plan:\n1. Partial step"))
                     :stop-reason reason
                   ) ;pi-assistant-message
              ) ;msg
             ) ;
          (handler 'agent_end (list (cons 'messages (list msg))))
        ) ;let
      ) ;lambda
      '("length" "error" "aborted")
    ) ;for-each
    (let ((ch (make-chan 1)))
      (pi-abort-arm-chan! ch)
      (chan-send! ch 'abort 0)
      (dynamic-wind (lambda () #t)
        (lambda ()
          (handler 'agent_end
            (list
              (cons 'messages
                (list (pi-assistant-message (list (pi-text-block "Plan:\n1. Partial step"))
                        :stop-reason "stop"
                      ) ;pi-assistant-message
                ) ;list
              ) ;cons
            ) ;list
          ) ;handler
        ) ;lambda
        (lambda () (pi-abort-reset!))
      ) ;dynamic-wind
    ) ;let
    (check previews => 0)
    (check executed => 0)
    (check active => '("edit" "read"))
    (check-false (path-exists? (path out-file)))
    (let ((msg (pi-assistant-message (list (pi-text-block "Plan:\n1. Complete step"))
                 :stop-reason "stop"
               ) ;pi-assistant-message
          ) ;msg
         ) ;
      (handler 'agent_end (list (cons 'messages (list msg))))
    ) ;let
    (if auto
      (begin
        (check previews => 0)
        (check executed => 1)
      ) ;begin
      (begin
        (check previews => 1)
        (check executed => 1)
      ) ;begin
    ) ;if
    (check-false (path-exists? (path out-file)))
  ) ;let*
) ;define

(check-abnormal-stops #f)
(check-abnormal-stops #t)

(check-report)
