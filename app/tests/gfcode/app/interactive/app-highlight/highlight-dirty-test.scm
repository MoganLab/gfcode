;; %pi-app-pump-highlight!
;; 基于 dirty 标记按需巡检当前轮工具卡片，验证标记生命周期、快速返回、
;; 版本去重、通道部分投递重试及重复完成事件恢复。
;;
;; 语法
;; ----
;; (%pi-app-pump-highlight! app)
;;
;; 参数
;; ----
;; app：使用虚拟终端的应用实例。
;;
;; 返回值
;; ------
;; 不使用返回值；dirty 为 #f 时不访问工具卡片列表；完整扫描结束后清除 dirty，
;; 通道已满导致投递中断时保留 dirty，后续轮询只提交尚未成功投递的版本。

(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (only (liii list) filter)
  (gfcode app interactive app)
  (gfcode app interactive app-diff)
  (gfcode app interactive app-highlight)
  (gfcode app interactive state)
  (only (gfcode app interactive views tool-card) %tool-card-live-view)
  (only (gfcode app interactive views highlight-view) %highlight-requested)
) ;import

(check-set-mode! 'report-failed)

(define (make-app)
  (make-pi-app
    :terminal     (make-virtual-terminal 80 24)
    :handler      (lambda args #f)
    :bash-handler (lambda args #f)
  ) ;make-pi-app
) ;define

(define (emit app . events)
  (for-each (lambda (ev) (chan-send! (pi-app-event-chan app) ev 100)) events)
  (pi-app-poll-events! app)
) ;define

(define (start id name)
  (list 'tool_execution_start
    id
    name
    (list (cons "path" (string-append id ".scm")))
  ) ;list
) ;define

(define (end id name ok?)
  (list 'tool_execution_end
    id
    name
    (list (cons "path" (string-append id ".scm")))
    (not ok?)
    (if ok? "Saved" "Failed")
  ) ;list
) ;define

(define (diff run id text added removed)
  (list 'diff_result run id (string-append id ".scm") text added removed 1)
) ;define

(define (drain-all app)
  (let loop
    ((acc '()))
    (let ((job (chan-try-recv! (%pi-app-display-jobs app) #f)))
      (if job (loop (cons job acc)) (reverse acc))
    ) ;let
  ) ;let
) ;define

(define (highlight-jobs jobs)
  (filter (lambda (j) (eq? (car j) 'diff_highlight_job)) jobs)
) ;define

(define (fill-jobs app n)
  (do ((i 0 (+ i 1)))
    ((= i n))
    (chan-try-send! (%pi-app-display-jobs app) (list 'placeholder i))
  ) ;do
) ;define

;; 1. 非 dirty 快速返回：注册表中放入非卡片哨兵也不会被读取内容。
(let ((app (make-app)))
  (emit app '(run_started 1))
  (%pi-app-tool-cards-set! app (list (cons 'sentinel 'not-a-card)))
  (%pi-app-pump-highlight! app)
  (%pi-app-pump-highlight! app)
  (check (%pi-app-tool-cards app) => (list (cons 'sentinel 'not-a-card)))
) ;let

;; 2. 工具类型、状态、统计信息决定 dirty 与投递行为。
(let ((app (make-app)))
  (emit app
    '(run_started 1)
    (start "r" "read")
    (end "r" "read" #t)
    (diff 1 "r" "+read\n" 1 0)
    (start "stats" "edit")
    (end "stats" "edit" #t)
    (diff 1 "stats" #f 3 2)
    (start "err" "edit")
    (end "err" "edit" #f)
    (diff 1 "err" "+err\n" 1 0)
  ) ;emit
  (check-false (%pi-app-highlight-dirty? app))
  (check (highlight-jobs (drain-all app)) => '())
) ;let

;; 3. 早到与迟到 diff 投递一次后清除 dirty，worker 未返回结果也不影响快速返回。
(let ((app (make-app)))
  (emit app
    '(run_started 1)
    (start "early" "edit")
    (diff 1 "early" "+early\n" 1 0)
  ) ;emit
  (check-false (%pi-app-highlight-dirty? app))
  (emit app (end "early" "edit" #t))
  (check-false (%pi-app-highlight-dirty? app))
  (let ((jobs (highlight-jobs (drain-all app))))
    (check (length jobs) => 1)
    (check (list-ref (car jobs) 2) => "early")
  ) ;let
  (emit app
    (start "late" "write")
    (end "late" "write" #t)
    (diff 1 "late" "+late\n" 1 0)
  ) ;emit
  (check-false (%pi-app-highlight-dirty? app))
  (let ((jobs (highlight-jobs (drain-all app))))
    (check (length jobs) => 1)
    (check (list-ref (car jobs) 2) => "late")
  ) ;let
  (do ((i 0 (+ i 1)))
    ((= i 10))
    (%pi-app-pump-highlight! app)
  ) ;do
  (check (highlight-jobs (drain-all app)) => '())
) ;let

;; 4. 部分投递成功：容量 16 的通道预填 15 个占位，A/B/C 只先提交一个，其余保留重试。
(let ((app (make-app)))
  (fill-jobs app 15)
  (emit app
    '(run_started 1)
    (start "A" "edit")
    (start "B" "edit")
    (start "C" "edit")
    (end "A" "edit" #t)
    (end "B" "edit" #t)
    (end "C" "edit" #t)
    (diff 1 "A" "+a\n" 1 0)
    (diff 1 "B" "+b\n" 1 0)
    (diff 1 "C" "+c\n" 1 0)
  ) ;emit
  (check-true (%pi-app-highlight-dirty? app))
  (let ((first-jobs (highlight-jobs (drain-all app))))
    (check (length first-jobs) => 1)
    (check-true (%pi-app-highlight-dirty? app))
    (%pi-app-pump-highlight! app)
    (check-false (%pi-app-highlight-dirty? app))
    (let* ((rest-jobs (highlight-jobs (drain-all app)))
           (all-jobs (append first-jobs rest-jobs))
           (ids (map caddr all-jobs))
          ) ;
      (check (length rest-jobs) => 2)
      (check (and (member "A" ids) (member "B" ids) (member "C" ids) #t) => #t)
    ) ;let*
    (do ((i 0 (+ i 1)))
      ((= i 5))
      (%pi-app-pump-highlight! app)
    ) ;do
    (check (highlight-jobs (drain-all app)) => '())
  ) ;let
) ;let

;; 5. 等待重试期间结算不清除 dirty；结算后迟到的 diff 也可投递。
(let ((app (make-app)))
  (fill-jobs app 16)
  (emit app
    '(run_started 1)
    (start "s" "edit")
    (end "s" "edit" #t)
    (diff 1 "s" "+s\n" 1 0)
  ) ;emit
  (check-true (%pi-app-highlight-dirty? app))
  (emit app '(agent_settled #f))
  (check-true (%pi-app-highlight-dirty? app))
  (emit app (start "t" "edit") (end "t" "edit" #t) (diff 1 "t" "+t\n" 1 0))
  (check-true (%pi-app-highlight-dirty? app))
  (drain-all app)
  (%pi-app-pump-highlight! app)
  (check-false (%pi-app-highlight-dirty? app))
  (let ((ids (map caddr (highlight-jobs (drain-all app)))))
    (check (length ids) => 2)
    (check (and (member "s" ids) (member "t" ids) #t) => #t)
  ) ;let
) ;let

;; 6. 未提交请求因重复完成事件变为失败后，完整扫描清除 dirty；
;;    再次重复完成恢复成功状态时重新标记 dirty，且只提交一次。
(let ((app (make-app)))
  (fill-jobs app 16)
  (emit app
    '(run_started 1)
    (start "dup" "edit")
    (end "dup" "edit" #t)
    (diff 1 "dup" "+d\n" 1 0)
  ) ;emit
  (check-true (%pi-app-highlight-dirty? app))
  (emit app (end "dup" "edit" #f))
  (check-false (%pi-app-highlight-dirty? app))
  (emit app (end "dup" "edit" #t))
  (check-true (%pi-app-highlight-dirty? app))
  (drain-all app)
  (%pi-app-pump-highlight! app)
  (check-false (%pi-app-highlight-dirty? app))
  (let ((jobs (highlight-jobs (drain-all app))))
    (check (length jobs) => 1)
    (check (list-ref (car jobs) 2) => "dup")
  ) ;let
) ;let

;; 7. 跨轮次复用 call ID 与展示通道关闭均隔离或安全退出。
(let* ((app (make-app)) (jobs (%pi-app-display-jobs app)))
  (emit app
    '(run_started 1)
    (start "same" "edit")
    (end "same" "edit" #t)
    (diff 1 "same" "+old\n" 1 0)
  ) ;emit
  (drain-all app)
  (emit app '(run_started 2) (start "same" "edit") (end "same" "edit" #t))
  (fill-jobs app 16)
  (%pi-app-pump-highlight! app)
  (check-false (%pi-app-highlight-dirty? app))
  (drain-all app)
  (emit app (diff 2 "same" "+new\n" 1 0))
  (check-false (%pi-app-highlight-dirty? app))
  (let ((jobs-list (highlight-jobs (drain-all app))))
    (check (length jobs-list) => 1)
    (check (cadr (car jobs-list)) => 2)
    (check (list-ref (car jobs-list) 4) => "+new\n")
  ) ;let
  (chan-close! jobs)
  (emit app (start "other" "edit") (end "other" "edit" #t))
  (emit app (diff 2 "other" "+closed\n" 1 0))
  (let ((view (%tool-card-live-view (cdr (assoc "other" (%pi-app-tool-cards app))))))
    (check-true (%pi-app-highlight-dirty? app))
    (do ((i 0 (+ i 1)))
      ((= i 5))
      (%pi-app-pump-highlight! app)
    ) ;do
    (check-true (%pi-app-highlight-dirty? app))
    (check-false (%highlight-requested view))
  ) ;let
) ;let*

(check-report)
