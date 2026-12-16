;; pi-run-entries-parallel
;; 并行执行段桥接：注入 parallel-runner 时只把 ready 条目交给 runner，
;; blocked/skipped 复用预落定结果并按源顺序回填；未注入（或非过程）时
;; 保留父进程内顺序回退，abort 预检语义与第一阶段一致。
;;
;; 语法
;; ----
;; (pi-run-entries-parallel entries emit timeout opt-config)
;;
;; 参数
;; ----
;; entries : list?，preflight 条目列表（call/state/args/settled alist）。
;; emit : (or procedure? #f)，事件派发过程。
;; timeout : real?，工具执行超时时间（秒）。
;; opt-config : list?，可含 parallel-runner / execute-tool-call。
;;
;; 返回值
;; ----
;; list?，settled 结果 (tool-msg . term?) 按 entries 源顺序排列。
;; runner 收到 (ready-entries exec emit settle timeout) 五参数，只含
;; ready 条目；runner 非过程时走顺序回退，不抛错。runner 的返回值必须是
;; 与 ready 条目数量一致的 proper list，否则抛 pi-runner-protocol-error。

(import (scheme base)
  (liii check)
  (liii go)
  (liii list)
  (liii string)
  (liii pi ai abort)
  (liii pi ai message)
  (liii pi ai tools result)
  (liii pi agent tools-shared)
  (liii pi agent tools-exec)
  (liii pi agent tools-parallel)
) ;import

(check-set-mode! 'report-failed)

(define (make-call id name)
  (list (cons 'id id) (cons 'name name) (cons 'arguments '()))
) ;define

(define (make-ready id name)
  (let ((call (make-call id name)))
    (list (cons 'call call)
      (cons 'state 'ready)
      (cons 'args '())
      (cons 'settled #f)
    ) ;list
  ) ;let
) ;define

(define (make-skipped id name reason)
  (list (cons 'call (make-call id name))
    (cons 'state 'skipped)
    (cons 'args '())
    (cons 'settled (cons (pi-make-tool-result-msg id name reason #t) #f))
  ) ;list
) ;define

(define (msg-text msg)
  (pi-text-block-text (car (pi-tool-result-message-content msg)))
) ;define

(define (make-recorder)
  (let ((events '()))
    (cons
      (lambda (ev-type . args) (set! events (cons (cons ev-type args) events)) #t)
      (lambda () (reverse events))
    ) ;cons
  ) ;let
) ;define

;; 1. 注入 runner：只收到 ready 条目；blocked/skipped 预落定结果按源顺序
;;    回填；settle 回调逐条调用并发 tool_execution_end
(let* ((rec (make-recorder))
       (emit (car rec))
       (seen #f)
       (runner
         (lambda (ready exec emit settle timeout)
           (set! seen (map (lambda (e) (%call-id (%entry-ref e 'call))) ready))
           (map
             (lambda (e)
               (settle e
                 (cons
                   (pi-tool-result (string-append "R:" (%call-name (%entry-ref e 'call))) #f)
                   5
                 ) ;cons
               ) ;settle
             ) ;lambda
             ready
           ) ;map
         ) ;lambda
       ) ;runner
       (entries (list (make-ready "c1" "toolA")
                  (make-skipped "c2" "toolB" "skipped-by-test")
                  (make-ready "c3" "toolC")
                ) ;list
       ) ;entries
       (cfg (list (cons 'parallel-runner runner)))
       (settled (pi-run-entries-parallel entries emit 10 cfg))
      ) ;
  (check seen => '("c1" "c3"))
  (check
    (map (lambda (s) (pi-tool-result-message-tool-call-id (car s))) settled)
    =>
    '("c1" "c2" "c3")
  ) ;check
  (check
    (map (lambda (s) (msg-text (car s))) settled)
    =>
    '("R:toolA" "skipped-by-test" "R:toolC")
  ) ;check
  (check
    (map (lambda (s) (pi-tool-result-message-is-error (car s))) settled)
    =>
    '(#f #t #f)
  ) ;check
  ;; settle 只为 ready 条目发 end 事件；skipped 的 end 已在 preflight 发过
  (check (map car ((cdr rec))) => '(tool_execution_end tool_execution_end))
) ;let*

;; 2. runner 协议：exec 回调组装执行器 opts（含 timeout）；emit 与
;;    timeout 原样传给 runner；settle 结果直接成为回填结果
(let* ((marker-emit (lambda args #t))
       (seen-emit #f)
       (seen-timeout #f)
       (seen-opts #f)
       (runner
         (lambda (ready exec emit settle timeout)
           (set! seen-emit emit)
           (set! seen-timeout timeout)
           (map
             (lambda (e)
               (let ((opts (exec e)))
                 (set! seen-opts opts)
                 (settle e (cons (pi-tool-result "via-exec" #f) 0))
               ) ;let
             ) ;lambda
             ready
           ) ;map
         ) ;lambda
       ) ;runner
       (cfg (list (cons 'parallel-runner runner)))
       (settled (pi-run-entries-parallel (list (make-ready "x1" "toolX")) marker-emit 7 cfg)
       ) ;settled
      ) ;
  (check-true (eq? seen-emit marker-emit))
  (check seen-timeout => 7)
  ;; %exec-opts 组装的 opts 以 :timeout 7 开头（普通工具不带 on-update）
  (check (car seen-opts) => :timeout)
  (check (cadr seen-opts) => 7)
  (check (msg-text (car (car settled))) => "via-exec")
) ;let*

;; 3. 未注入 runner：顺序回退，逐个执行并落定（与第一阶段等价）
(let* ((rec (make-recorder))
       (emit (car rec))
       (order '())
       (exec (lambda (name args . opts)
               (set! order (cons name order))
               (pi-tool-result (string-append "out:" name) #f)
             ) ;lambda
       ) ;exec
       (cfg (list (cons 'execute-tool-call exec)))
       (entries (list (make-ready "c1" "toolA") (make-ready "c2" "toolB")))
       (settled (pi-run-entries-parallel entries emit 10 cfg))
      ) ;
  (check (reverse order) => '("toolA" "toolB"))
  (check
    (map (lambda (s) (msg-text (car s))) settled)
    =>
    '("out:toolA" "out:toolB")
  ) ;check
  (check (map car ((cdr rec))) => '(tool_execution_end tool_execution_end))
) ;let*

;; 4. inline + abort：首个工具执行时 arm abort，其余不执行、落定为中止
(let* ((ch (make-chan 1))
       (exec-count 0)
       (exec (lambda (name args . opts)
               (set! exec-count (+ exec-count 1))
               (chan-send! ch 'abort 0)
               (pi-tool-result "first" #f)
             ) ;lambda
       ) ;exec
       (cfg (list (cons 'execute-tool-call exec)))
       (entries (list (make-ready "c1" "toolA") (make-ready "c2" "toolB")))
      ) ;
  (pi-abort-arm-chan! ch)
  (let ((settled (pi-run-entries-parallel entries #f 10 cfg)))
    (check exec-count => 1)
    (check (msg-text (car (car settled))) => "first")
    (check (msg-text (car (cadr settled))) => "Tool call aborted by user")
    (check (pi-tool-result-message-is-error (car (cadr settled))) => #t)
  ) ;let
  (pi-abort-reset!)
) ;let*

;; 5. runner 非过程：走 inline 回退，不抛错
(let* ((exec (lambda (name args . opts) (pi-tool-result "ok" #f)))
       (cfg (list (cons 'execute-tool-call exec) (cons 'parallel-runner "not-a-procedure"))
       ) ;cfg
       (settled (pi-run-entries-parallel (list (make-ready "c1" "toolA")) #f 10 cfg))
      ) ;
  (check (msg-text (car (car settled))) => "ok")
) ;let*

;; 6. runner 协议校验：过短、过长及非 proper list 的结果均拒绝

(define (make-result-runner results)
  (lambda (ready exec emit settle timeout) results)
) ;define

(define (check-invalid-runner-results results)
  (check-catch 'pi-runner-protocol-error
    (pi-run-entries-parallel (list (make-ready "c1" "toolA") (make-ready "c2" "toolB"))
      #f
      10
      (list (cons 'parallel-runner (make-result-runner results)))
    ) ;pi-run-entries-parallel
  ) ;check-catch
) ;define

(check-invalid-runner-results '())
(check-invalid-runner-results '((unused . 0) (unused . 0) (unused . 0)))
(check-invalid-runner-results '((unused . 0) . improper-tail))

(check-report)
