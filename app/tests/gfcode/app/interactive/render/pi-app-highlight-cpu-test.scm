;; pi-app-highlight-cpu-test
;; 高亮巡检微基准与 PR 2 + PR 3 综合 busy CPU 对照。
;; 通过带调用编号的工具事件真实填充当前轮 %pi-app-tool-cards 注册表；
;; 使用 120x40 虚拟终端，不启动后台 worker。
;;
;; 语法
;; ----
;; (pi-app-highlight-cpu-test)
;;
;; 参数
;; ----
;; 无
;;
;; 返回值
;; ------
;; any
;; 测试用例无返回值；默认跳过，设置 GF_PI_RENDER_CPU_TEST=1 时输出性能数据并执行相对护栏断言。

(import (scheme base)
  (only (scheme char) string-ci=?)
  (scheme process-context)
  (liii check)
  (liii go)
  (liii tui)
  (liii time)
  (only (liii date-time current-time) current-monotonic-millis)
  (only (liii os) putenv)
  (only (liii pi agent queue) pi-queue-set-busy! pi-queue-busy?)
  (gfcode app interactive app)
  (only (gfcode app interactive app-completion) completion-poll!)
  (only (gfcode app interactive app-diff)
    %pi-app-current-diff-id
    %pi-app-highlight-dirty?
  ) ;only
  (only (gfcode app interactive app-highlight) %pi-app-pump-highlight!)
  (only (gfcode app interactive render) %pi-app-handle-resize!)
  (only (gfcode app interactive worker-spawn) pi-worker-spawn-poll-errors!)
  (gfcode app interactive state)
) ;import

(check-set-mode! 'report)

(unless (get-environment-variable "HOME")
  (putenv "HOME" "/tmp")
) ;unless

(define %cpu-test-enabled?
  (let ((v (get-environment-variable "GF_PI_RENDER_CPU_TEST")))
    (and v
      (not (string=? v ""))
      (not (string-ci=? v "0"))
      (not (string-ci=? v "false"))
    ) ;and
  ) ;let
) ;define

(define (make-bench-app)
  (make-pi-app
    :terminal     (make-virtual-terminal :width 120 :height 40)
    :handler      (lambda _ #t)
    :bash-handler (lambda _ (values "" 0))
  ) ;make-pi-app
) ;define

(define (drain-display-jobs! app)
  (let loop
    ((jobs (%pi-app-display-jobs app)))
    (when (chan-try-recv! jobs #f)
      (loop jobs)
    ) ;when
  ) ;let
) ;define

(define (make-bench-app-with-tools n-cards)
  (let* ((app (make-bench-app)) (ch (pi-app-event-chan app)) (pending 0))
    (chan-send! ch '(run_started 1) 100)
    (pi-app-poll-events! app)
    (do ((i 0 (+ i 1)))
      ((= i n-cards))
      (let ((id (string-append "call-" (number->string i))))
        (chan-send! ch (list 'tool_execution_start id "edit" '(("path" . "p"))) 100)
        (chan-send! ch
          (list 'tool_execution_end id "edit" '(("path" . "p")) #f "Saved" 1)
          100
        ) ;chan-send!
        (chan-send! ch (list 'diff_result 1 id "p" "+added line\n" 1 0 1) 100)
      ) ;let
      (set! pending (+ pending 3))
      (when (>= pending 24)
        (pi-app-poll-events! app)
        (set! pending 0)
      ) ;when
    ) ;do
    (when (> pending 0)
      (pi-app-poll-events! app)
    ) ;when
    (let ((limit (+ (quotient (+ n-cards 15) 16) 2)))
      (do ((i 0 (+ i 1)))
        ((or (>= i limit) (not (%pi-app-highlight-dirty? app))))
        (drain-display-jobs! app)
        (%pi-app-pump-highlight! app)
      ) ;do
    ) ;let
    (drain-display-jobs! app)
    (check-false (%pi-app-highlight-dirty? app))
    app
  ) ;let*
) ;define

(define (run-busy-bench label app bash-running?)
  (let* ((q (pi-app-queue app)) (frames 0) (timer-ticks 0))
    (pi-queue-set-busy! q)
    (pi-app-render! app)
    (let ((c0 (thread-time-ns)) (t0 (current-monotonic-millis)))
      (let spin
        ()
        (when (< (- (current-monotonic-millis) t0) 3000)
          (pi-worker-spawn-poll-errors!)
          (pi-app-poll-events! app)
          (when (completion-poll! app)
            (pi-app-render! app)
          ) ;when
          (%pi-app-handle-resize! app)
          (unless (terminal-poll-key (pi-app-term app))
            (when (pi-app-working-tick! app)
              (set! frames (+ frames 1))
            ) ;when
            (when (pi-app-flash-tick! app)
              (pi-app-render! app)
            ) ;when
            (when (pi-app-tool-timer-tick! app)
              (set! timer-ticks (+ timer-ticks 1))
            ) ;when
            (sleep 0.01)
          ) ;unless
          (spin)
        ) ;when
      ) ;let
      (let* ((cpu-ms (/ (- (thread-time-ns) c0) 1000000.0))
             (wall-ms (- (current-monotonic-millis) t0))
             (pct (* 100 (/ cpu-ms (max 1 wall-ms))))
            ) ;
        (format #t
          "~a：墙钟 ~ams，主线程 CPU ~ams ≈ ~a%，Working ~a 帧，计时器刷新 ~a 次~%"
          label wall-ms cpu-ms pct frames timer-ticks
        ) ;format
        (check-true (pi-queue-busy? q))
        (check-true (> frames 1))
        (when bash-running?
          (check-true (> timer-ticks 0))
        ) ;when
      ) ;let*
    ) ;let
  ) ;let*
) ;define

(when %cpu-test-enabled?
  (let ((costs '()))
    (for-each
      (lambda (n-cards)
        (let ((app (make-bench-app-with-tools n-cards)))
          (check (%pi-app-current-diff-id app) => 1)
          (check (length (%pi-app-tool-cards app)) => n-cards)
          (do ((i 0 (+ i 1)))
            ((= i 2000))
            (when (= (modulo i 10) 0)
              (drain-display-jobs! app)
            ) ;when
            (%pi-app-pump-highlight! app)
          ) ;do
          (drain-display-jobs! app)
          (%pi-app-pump-highlight! app)
          (drain-display-jobs! app)
          (check (%pi-app-highlight-dirty? app) => #f)
          (let ((c0 (thread-time-ns)))
            (do ((i 0 (+ i 1)))
              ((= i 20000))
              (%pi-app-pump-highlight! app)
            ) ;do
            (set! costs (cons (cons n-cards (- (thread-time-ns) c0)) costs))
          ) ;let
        ) ;let
      ) ;lambda
      '(0 100 400)
    ) ;for-each
    (set! costs (reverse costs))
    (for-each
      (lambda (pair)
        (let ((ns-per (inexact->exact (round (/ (cdr pair) 20000)))))
          (format #t
            "highlight pump 当前轮 ~a 卡片：总 CPU ~ams，平均 ~a ns/次~%"
            (car pair)
            (/ (cdr pair) 1000000.0)
            ns-per
          ) ;format
        ) ;let
      ) ;lambda
      costs
    ) ;for-each
    (let ((zero-c (cdar costs)) (many-c (cdar (reverse costs))))
      (check-true (< many-c (* 5 (max 150000000 zero-c))))
    ) ;let
  ) ;let
) ;when

(when %cpu-test-enabled?
  (for-each
    (lambda (scenario)
      (let* ((n-cards (car scenario))
             (bash? (cdr scenario))
             (app (make-bench-app-with-tools n-cards))
            ) ;
        (check (length (%pi-app-tool-cards app)) => n-cards)
        (when bash?
          (chan-send! (pi-app-event-chan app)
            '(tool_execution_start "bench-bash"
               "bash"
               (("command" . "sleep 100")))
            100
          ) ;chan-send!
          (pi-app-poll-events! app)
        ) ;when
        (check-false (%pi-app-highlight-dirty? app))
        (run-busy-bench (if bash?
                          (string-append "busy 综合（"
                            (number->string n-cards)
                            " 卡片 + 运行中 Bash）"
                          ) ;string-append
                          (string-append "busy 综合（" (number->string n-cards) " 卡片）")
                        ) ;if
          app
          bash?
        ) ;run-busy-bench
      ) ;let*
    ) ;lambda
    '((0 . #f) (100 . #f) (160 . #f) (400 . #f) (160 . #t))
  ) ;for-each
) ;when

(unless %cpu-test-enabled?
  (format #t
    "[skipped] pi-app-highlight-cpu-test：设置 GF_PI_RENDER_CPU_TEST=1 启用~%"
  ) ;format
) ;unless

(check-report)
