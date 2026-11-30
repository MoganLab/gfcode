;; turn_end 扩展事件桥
;; 每次请求结束派发 turn_end（轮号与回复），整次运行仅结算一次 agent_end。
;;
;; 语法
;; ----
;; (run-agent-loop config initial-messages system-prompt emit ...)
;;
;; 参数
;; ----
;; config 含 emit-extension-event；其余同 run-agent-loop。
;;
;; 返回值
;; ----
;; before_agent_start 改写 system-prompt；每轮 context 改写 messages，不改历史。
;; turn_end payload 包含 turn 和 message，在最后一次 agent_end 之前。
;; 无 emit-extension-event 时不派发扩展事件，不影响主循环。

(import (scheme base) (liii check) (liii pi ai message) (liii pi agent loop))

(check-set-mode! 'report-failed)

(let* ((events '())
       (cfg
         (list '(tools)
           '(provider . "google")
           '(models-store)
           (cons 'emit-extension-event
             (lambda (event-type payload)
               (set! events (cons (cons event-type payload) events))
               '((action . continue))
             ) ;lambda
           ) ;cons
         ) ;list
       ) ;cfg
       (mock-req
         (lambda (provider cfg msgs sp tools on-stream to)
           (pi-assistant-message (list (list (cons 'type "text") (cons 'text "ok")))
             :stop-reason "stop"
             :usage       '((input . 1) (output . 1) (total . 2))
           ) ;pi-assistant-message
         ) ;lambda
       ) ;mock-req
      ) ;
  (run-agent-loop cfg (list (pi-user-message "hi")) "" #f 10 0 0 #f mock-req)
  (let ((names (reverse (map car events))))
    (check-true (pair? (memq 'turn_end names)))
    ;; turn_end 在 agent_end 之前
    (check-true (> (length (memq 'turn_end names)) (length (memq 'agent_end names)))
    ) ;check-true
    (check
      (cdr (assoc 'turn (cdr (assq 'turn_end events))))
      =>
      0
    ) ;check
  ) ;let
) ;let*

(let ((requests 0) (ended '()) (settled 0) (pending '("again")))
  (define (event name payload)
    (case name
     ((turn_end) (set! ended (cons (cdr (assq 'turn payload)) ended)))
     ((agent_end) (set! settled (+ settled 1)))
    ) ;case
    (list
      (cons 'payload
        (case name
         ((before_agent_start) '((system-prompt . "override")))
         ((context) (list (cons 'messages (list (pi-user-message "filtered")))))
         (else payload)
        ) ;case
      ) ;cons
    ) ;list
  ) ;define
  (define (request provider cfg msgs sp tools on-stream timeout)
    (set! requests (+ requests 1))
    (check (pi-user-message-content (car msgs)) => "filtered")
    (check sp => "override")
    (pi-assistant-message '() :stop-reason "stop")
  ) ;define
  (let ((result
          (run-agent-loop
            (list (cons 'emit-extension-event event)
              (cons 'get-follow-up-messages
                (lambda () (let ((batch pending)) (set! pending '()) batch))
              ) ;cons
            ) ;list
            (list (pi-user-message "original"))
            "base"
            #f
            10
            0
            0
            #f
            request
          ) ;run-agent-loop
        ) ;result
       ) ;
    (check (pi-user-message-content (car result)) => "original")
  ) ;let
  (check requests => 2)
  (check (reverse ended) => '(0 1))
  (check settled => 1)
) ;let

(check-report)
