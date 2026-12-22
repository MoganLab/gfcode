;; review-fix-todo
;; 手动修复批次的会话生命周期、消息过滤和清理适配。
;;
;; 语法
;; ----
;; (review-fix-todo op ctx data)
;;
;; 参数
;; ----
;; op : symbol? session_start / start / turn_end / agent_end / abort / clear。
;; ctx : extension-context? 会话上下文。data : any 操作数据。
;;
;; 返回值
;; ----
;; boolean，已处理返回 #t；无活动批次或空选择返回 #f。

(import (liii check)
  (liii list)
  (liii string)
  (liii pi ai message)
  (liii pi code core extensions)
  (gfcode code-review fix-todo)
  (gfcode code-review parse)
) ;import
(check-set-mode! 'report-failed)

(define (finding sev file line cat msg)
  (make-pi-review-finding sev file line cat msg #f)
) ;define

(define (make-recorder)
  (let ((events '()))
    (list
      (cons 'ui
        (lambda (key title value . opts)
          (set! events (append events (list (list key title value opts))))
          #t
        ) ;lambda
      ) ;cons
      (cons 'events (lambda () events))
      (cons 'clear! (lambda () (set! events '())))
    ) ;list
  ) ;let
) ;define

(define (rec-ref r k)
  (cdr (assq k r))
) ;define

(define (make-ctx rec)
  (make-extension-context
    :notify (lambda (text) ((rec-ref rec 'ui) 'notify "notify" text))
    :extra  (list (cons 'ui (rec-ref rec 'ui)))
  ) ;make-extension-context
) ;define

(define (last-ui rec key title)
  (let loop
    ((xs (reverse ((rec-ref rec 'events)))))
    (cond ((null? xs) #f)
          ((and (eq? (caar xs) key) (equal? (cadr (car xs)) title)) (car xs))
          (else (loop (cdr xs)))
    ) ;cond
  ) ;let
) ;define

(define selected
  (list (cons 1 (finding "CRITICAL" "a.scm" 10 "crash" "First description"))
    (cons 3 (finding "HIGH" "b.scm" 20 "bug" "Third description"))
    (cons 5 (finding "HIGH" "c.scm" #f "perf" "Fifth description"))
    (cons 7 (finding "INFO" "d.scm" 30 "style" "Seventh description"))
  ) ;list
) ;define

;; 1. 完整生命周期：非连续原编号、消息过滤、未确认结算与幂等清理
(let ((rec (make-recorder)))
  (let ((ctx (make-ctx rec)))
    (check (review-fix-todo 'turn_end ctx '((message . #f))) => #f)
    (check (review-fix-todo 'session_start ctx #f) => #t)
    (check (review-fix-todo 'start ctx '()) => #f)
    ((rec-ref rec 'clear!))
    (check (review-fix-todo 'start ctx selected) => #t)
    (check (caddr (last-ui rec 'status "review-fix")) => "🔧 Fix 0/4")
    (check
      (map (lambda (e) (cdr (assq 'id e)))
        (caddr (last-ui rec 'widget "todos-snapshot"))
      ) ;map
      =>
      '(1 3 5 7)
    ) ;check
    (let ((w (last-ui rec 'widget "review-fix")))
      (check (cadddr w) => '(((placement . aboveEditor))))
    ) ;let

    (review-fix-todo 'turn_end
      ctx
      (list (cons 'turn 1)
        (cons 'message
          (pi-assistant-message
            (list (pi-thinking-block "[FIX:3:FIXED]")
              (pi-text-block "[FIX:1:START] [FIX:3:SKIPPED]")
              (pi-text-block "[FIX:99:FIXED] [FIX:0:FIXED]")
              (list 'toolCall (list (cons 'type "text") (cons 'text "[FIX:7:FIXED]")))
            ) ;list
            :stop-reason "toolUse"
          ) ;pi-assistant-message
        ) ;cons
      ) ;list
    ) ;review-fix-todo
    (review-fix-todo 'turn_end
      ctx
      '((message (role . "toolResult") (content "[FIX:1:FIXED]")))
    ) ;review-fix-todo
    (review-fix-todo 'turn_end
      ctx
      (list (cons 'message (pi-user-message "[FIX:7:FIXED]")))
    ) ;review-fix-todo
    (review-fix-todo 'turn_end
      ctx
      (list (cons 'message (pi-assistant-message "全部完成")))
    ) ;review-fix-todo
    (check
      (map (lambda (e) (cdr (assq 'status e)))
        (caddr (last-ui rec 'widget "todos-snapshot"))
      ) ;map
      =>
      '(in-progress skipped pending pending)
    ) ;check

    (review-fix-todo 'turn_end
      ctx
      (list (cons 'turn 2)
        (cons 'message
          (pi-assistant-message (list (pi-text-block "[FIX:5:FIXED]"))
            :stop-reason "stop"
          ) ;pi-assistant-message
        ) ;cons
      ) ;list
    ) ;review-fix-todo
    (check (caddr (last-ui rec 'status "review-fix")) => "🔧 Fix 1/4")

    ((rec-ref rec 'clear!))
    (check
      (review-fix-todo 'agent_end
        ctx
        (list
          (cons 'messages
            (list (pi-user-message "[FIX:7:FIXED]")
              (pi-assistant-message "[FIX:7:FAILED]" :stop-reason "stop")
              (pi-tool-result-message "id" "bash" '("r") #f)
            ) ;list
          ) ;cons
        ) ;list
      ) ;review-fix-todo
      =>
      #t
    ) ;check
    (let ((ns (filter (lambda (e) (eq? (car e) 'notify)) ((rec-ref rec 'events)))))
      (check (length ns) => 1)
      (check-true (string-contains? (caddr (car ns))
                    "1/4 fixed, 1 skipped, 1 failed, 1 unconfirmed."
                  ) ;string-contains?
      ) ;check-true
    ) ;let
    (check (caddr (last-ui rec 'widget "review-fix")) => #f)
    (check (caddr (last-ui rec 'status "review-fix")) => #f)

    ((rec-ref rec 'clear!))
    (check (review-fix-todo 'agent_end ctx '((messages))) => #f)
    (check
      (review-fix-todo 'turn_end
        ctx
        (list (cons 'message (pi-assistant-message "[FIX:1:FIXED]")))
      ) ;review-fix-todo
      =>
      #f
    ) ;check
    (check (review-fix-todo 'abort ctx #f) => #f)
    (check ((rec-ref rec 'events)) => '())
  ) ;let
) ;let

;; 2. 中止与异常清理
(let* ((rec (make-recorder)) (ctx (make-ctx rec)))
  (review-fix-todo 'start ctx selected)
  (review-fix-todo 'turn_end
    ctx
    (list (cons 'message (pi-assistant-message "[FIX:1:FIXED]")))
  ) ;review-fix-todo
  ((rec-ref rec 'clear!))
  (check
    (review-fix-todo 'agent_end
      ctx
      (list (cons 'messages (list (pi-assistant-message "partial" :stop-reason "aborted")))
      ) ;list
    ) ;review-fix-todo
    =>
    #t
  ) ;check
  (check (review-fix-todo 'abort ctx #f) => #f)
  (let ((ns (filter (lambda (e) (eq? (car e) 'notify)) ((rec-ref rec 'events)))))
    (check (length ns) => 1)
    (check-true (string-contains? (caddr (car ns)) "1/4 fixed"))
    (check-true (string-contains? (caddr (car ns)) "3 unconfirmed"))
  ) ;let
) ;let*

(let* ((rec (make-recorder)) (ctx (make-ctx rec)))
  (review-fix-todo 'start ctx selected)
  ((rec-ref rec 'clear!))
  (check (review-fix-todo 'clear ctx #f) => #t)
  (check (review-fix-todo 'clear ctx #f) => #f)
  (check
    (filter (lambda (e) (eq? (car e) 'notify)) ((rec-ref rec 'events)))
    =>
    '()
  ) ;check
) ;let*

;; 3. 多会话隔离：旧会话清理不影响新会话批次，连续 Review 不复用旧状态
(let* ((r1 (make-recorder))
       (r2 (make-recorder))
       (c1 (make-ctx r1))
       (c2 (make-ctx r2))
      ) ;
  (review-fix-todo 'start c1 (list (cons 1 (finding "HIGH" "a" 1 "b" "m"))))
  (review-fix-todo 'session_start c2 #f)
  (review-fix-todo 'start c2 (list (cons 2 (finding "HIGH" "a" 1 "b" "m"))))
  (review-fix-todo 'turn_end
    c1
    (list (cons 'message (pi-assistant-message "[FIX:1:FIXED]")))
  ) ;review-fix-todo
  (check (caddr (last-ui r2 'status "review-fix")) => "🔧 Fix 0/1")
  (review-fix-todo 'clear c1 #f)
  (check (caddr (last-ui r2 'status "review-fix")) => "🔧 Fix 0/1")
  (review-fix-todo 'session_start c2 #f)
  (check (caddr (last-ui r2 'status "review-fix")) => #f)
) ;let*

(check-report)
