;; pi-app-render-cpu-test
;; 量化整帧渲染和 busy 无事件轮询的主线程 CPU 开销。
;; 第 5 节显式保持队列 busy，模拟 Agent 等待响应时的前台轮询；
;; 使用虚拟终端和模拟处理器，不启动后台 worker，不计入真实终端 IO。
;;
;; 语法
;; ----
;; (pi-app-render-cpu-test)
;;
;; 参数
;; ----
;; 无
;;
;; 返回值
;; ------
;; any
;; 测试用例无返回值；耗时数据打印到标准输出，断言只做性能回退护栏。

(import (scheme base)
  (only (scheme char) string-ci=?)
  (scheme process-context)
  (liii check)
  (liii tui)
  (liii time)
  (only (liii pi agent queue) pi-queue-set-busy! pi-queue-busy?)
  (liii list)
  (liii date-time current-time)
  (liii string)
  (gfcode app interactive app)
  (only (gfcode app interactive app-completion) completion-poll!)
  (only (gfcode app interactive render) %pi-app-handle-resize!)
  (only (gfcode app interactive worker-spawn) pi-worker-spawn-poll-errors!)
  (gfcode app interactive state)
) ;import

(check-set-mode! 'report)

;; 临时禁用：本测试为 CPU 性能基准，绝对耗时受 CI 机器负载与并行度影响较大，
;; 在常规 CI 上易触发护栏误报。默认不执行；仅当显式设置环境变量
;; GF_PI_RENDER_CPU_TEST=1 时才启用，便于本地或专项性能回归验证。

(define %cpu-test-enabled?
  (let ((v (get-environment-variable "GF_PI_RENDER_CPU_TEST")))
    (and v
      (not (string=? v ""))
      (not (string-ci=? v "0"))
      (not (string-ci=? v "false"))
    ) ;and
  ) ;let
) ;define

;; 性能测量取多轮最小值：测试运行器默认并行执行多个用例，
;; 单轮测量会被其它用例的 CPU 争用放大，最小值更接近真实单跑成本

(define (best-of-3 measure)
  (let loop
    ((i 0) (best #f))
    (if (< i 3)
      (let ((v (measure)))
        (loop (+ i 1) (if (or (not best) (< v best)) v best))
      ) ;let
      best
    ) ;if
  ) ;let
) ;define

(define (make-bench-app)
  (make-pi-app
    :terminal     (make-virtual-terminal :width 120 :height 40)
    :handler      (lambda _ #t)
    :bash-handler (lambda _ (values "" 0))
  ) ;make-pi-app
) ;define

;; 1. 单帧渲染成本：空闲 app（无消息）连渲 200 帧
(when %cpu-test-enabled?
  (let ((app (make-bench-app)))
    (pi-app-render! app)
    (let* ((t0 (current-monotonic-millis))
           (n 200)
           (per-frame-us
             (best-of-3
               (lambda ()
                 (let ((c0 (thread-time-ns)))
                   (let loop
                     ((i 0))
                     (when (< i n)
                       (pi-app-render! app)
                       (loop (+ i 1))
                     ) ;when
                   ) ;let
                   (quotient (- (thread-time-ns) c0) (* n 1000))
                 ) ;let
               ) ;lambda
             ) ;best-of-3
           ) ;per-frame-us
           (wall (- (current-monotonic-millis) t0))
          ) ;
      (format #t "空闲 app：~a 帧，墙钟 ~ams，单帧 ~aμs~%" n wall
        per-frame-us
      ) ;format
      ;; 单帧渲染应在毫秒量级以下（性能回归护栏：>5ms/帧即视为异常）
      (check-true (< per-frame-us 5000))
    ) ;let*
  ) ;let
) ;when

;; 2. 追加消息卡片后整帧渲染的成本，不模拟事件通道或流式卡片合并
(when %cpu-test-enabled?
  (let ((app (make-bench-app)))
    ;; 预填 4 条历史消息卡片（含长短文本），更接近真实会话
    (pi-app-add-user-message! app "请帮我分析这个函数的性能问题")
    (pi-app-add-assistant-text! app
      (string-join
        (map (lambda (i)
               (string-append "第 "
                 (number->string i)
                 " 行：这里模拟一段中等长度的助手回复文本，包含中英文混合 content 与若干符号 ⠋ ✓。"
               ) ;string-append
             ) ;lambda
          (iota 30)
        ) ;map
        "\n"
      ) ;string-join
    ) ;pi-app-add-assistant-text!
    (pi-app-add-user-message! app "继续深入分析")
    (pi-app-add-assistant-text! app
      (string-join
        (map (lambda (i)
               (string-append "Reply line "
                 (number->string i)
                 ": some english text mixed with 中文 for width calculation benchmark."
               ) ;string-append
             ) ;lambda
          (iota 30)
        ) ;map
        "\n"
      ) ;string-join
    ) ;pi-app-add-assistant-text!
    (pi-app-render! app)
    (let* ((t0 (current-monotonic-millis))
           (n 300)
           (per-frame-us
             (best-of-3
               (lambda ()
                 (let ((c0 (thread-time-ns)))
                   (let loop
                     ((i 0))
                     (when (< i n)
                       ;; 模拟流式增量：每次追加一小段文本再整帧渲染
                       (pi-app-add-assistant-text! app (string-append "chunk-" (number->string i) " "))
                       (pi-app-render! app)
                       (loop (+ i 1))
                     ) ;when
                   ) ;let
                   (quotient (- (thread-time-ns) c0) (* n 1000))
                 ) ;let
               ) ;lambda
             ) ;best-of-3
           ) ;per-frame-us
           (wall (- (current-monotonic-millis) t0))
          ) ;
      (format #t
        "流式 app：~a 帧增量渲染，墙钟 ~ams，单帧 ~aμs~%" n wall
        per-frame-us
      ) ;format
      ;; 耗时仅作诊断：文本随每轮测量增长，且 CI 并行负载会放大绝对耗时。
      ;; 本测试针对 Working 动画的 CPU 回归护栏见第 5 节。
    ) ;let*
  ) ;let
) ;when

;; 3. 空闲主循环成本：模拟 1000 拍 (poll-events + frame-lines + 无变化渲染)
(when %cpu-test-enabled?
  (let ((app (make-bench-app)))
    (pi-app-render! app)
    (let* ((t0 (current-monotonic-millis))
           (n 1000)
           (per-tick-us
             (best-of-3
               (lambda ()
                 (let ((c0 (thread-time-ns)))
                   (let loop
                     ((i 0))
                     (when (< i n)
                       (pi-app-poll-events! app)
                       (pi-app-render! app)
                       (loop (+ i 1))
                     ) ;when
                   ) ;let
                   (quotient (- (thread-time-ns) c0) (* n 1000))
                 ) ;let
               ) ;lambda
             ) ;best-of-3
           ) ;per-tick-us
           (wall (- (current-monotonic-millis) t0))
          ) ;
      (format #t
        "空闲轮询一拍（poll+render 无变化）：~aμs（1000 拍墙钟 ~ams）~%"
        per-tick-us wall
      ) ;format
      ;; 空闲一拍应远小于 10ms 休眠本身
      (check-true (< per-tick-us 10000))
    ) ;let*
  ) ;let
) ;when

;; 4. 分段定位：帧计算 vs 屏幕差异提交 vs 终端尺寸查询
(when %cpu-test-enabled?
  (let ((app (make-bench-app)))
    (pi-app-render! app)
    (let* ((n 500)
           ;; 4a. terminal-size 单独成本（每帧被调 2~3 次）
           (c0 (thread-time-ns))
           (t (%pi-app-term app))
          ) ;
      (let loop
        ((i 0))
        (when (< i n)
          (terminal-size t)
          (terminal-size t)
          (terminal-size t)
          (loop (+ i 1))
        ) ;when
      ) ;let
      (let ((size-us (quotient (- (thread-time-ns) c0) (* n 1000))))
        (format #t "terminal-size ×3：~aμs/帧~%" size-us)
      ) ;let
      ;; 4b. frame-lines（布局与卡片渲染）单独成本
      (let ((frame-us
              (best-of-3
                (lambda ()
                  (let ((c1 (thread-time-ns)))
                    (let loop
                      ((i 0))
                      (when (< i n)
                        (pi-app-frame-lines app)
                        (loop (+ i 1))
                      ) ;when
                    ) ;let
                    (quotient (- (thread-time-ns) c1) (* n 1000))
                  ) ;let
                ) ;lambda
              ) ;best-of-3
            ) ;frame-us
           ) ;
        (format #t "pi-app-frame-lines：~aμs/帧~%" frame-us)
        ;; 4c. alt-screen-render!（diff + 提交）单独成本，用固定 frame
        (let*-values (((frame-lines _) (pi-app-frame-lines app)))
          (let* ((screen (pi-app-screen app))
                 (alt-us
                   (best-of-3
                     (lambda ()
                       (let ((c2 (thread-time-ns)))
                         (let loop
                           ((i 0))
                           (when (< i n)
                             (alt-screen-render! screen frame-lines)
                             (loop (+ i 1))
                           ) ;when
                         ) ;let
                         (quotient (- (thread-time-ns) c2) (* n 1000))
                       ) ;let
                     ) ;lambda
                   ) ;best-of-3
                 ) ;alt-us
                ) ;
            (format #t "alt-screen-render!（无变化帧）：~aμs/帧~%" alt-us)
            ;; 护栏：无变化帧的屏幕提交应 < 5ms；帧计算应 < 6ms
            ;; （绝对值随机器而异，取多轮最小值并留出余量，
            ;;   护栏用于拦截数量级回退而非精确计时）
            (check-true (< alt-us 5000))
            (check-true (< frame-us 6000))
          ) ;let*
        ) ;let*-values
      ) ;let
    ) ;let*
  ) ;let
) ;when

;; 5. 自定义 handler 同步返回后队列已恢复 idle，不通过 submit 模拟等待。
;; 对齐 run.scm 无按键、无补全任务的 busy 路径，记录实际触发的 Working 帧数。
(when %cpu-test-enabled?
  (let* ((app (make-bench-app)) (q (pi-app-queue app)) (frames 0))
    (pi-queue-set-busy! q)
    (pi-app-render! app)
    (check-true (pi-queue-busy? q))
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
            (pi-app-tool-timer-tick! app)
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
          "busy 无事件：墙钟 ~ams，主线程 CPU ~ams ≈ ~a%，Working ~a 帧~%"
          wall-ms cpu-ms pct frames
        ) ;format
        (check-true (pi-queue-busy? q))
        (check-true (> frames 1))
        (check-true (< pct 8))
      ) ;let*
    ) ;let
  ) ;let*
) ;when

;; 6. Bash 计时器巡检：无运行中 Bash 时，0/100/400 历史卡片下巡检本身不随历史线性增长。
(when %cpu-test-enabled?
  (let ((costs '()))
    (for-each
      (lambda (n-cards)
        (let ((app (make-bench-app)))
          (do ((i 0 (+ i 1)))
            ((= i n-cards))
            (pi-app-add-tool-result! app "read" '() 'success "ok")
          ) ;do
          (pi-app-tool-timer-tick! app)
          (let ((c0 (thread-time-ns)))
            (do ((i 0 (+ i 1)))
              ((= i 20000))
              (pi-app-tool-timer-tick! app)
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
        (format #t
          "bash-timer tick 历史 ~a 卡片：~aμs/20000拍~%"
          (car pair)
          (quotient (cdr pair) 20000)
        ) ;format
      ) ;lambda
      costs
    ) ;for-each
    (let ((zero-c (cdar costs)) (many-c (cdar (reverse costs))))
      (check-true (< many-c (* 5 (max 1000000 zero-c))))
    ) ;let
  ) ;let
) ;when

(unless %cpu-test-enabled?
  (format #t
    "[skipped] pi-app-render-cpu-test：默认禁用；设置 GF_PI_RENDER_CPU_TEST=1 启用~%"
  ) ;format
) ;unless

(check-report)
