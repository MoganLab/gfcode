;; pi-async-bash-poll
;; 非阻塞读取子进程输出并落定完成、abort 或超时结果。
;;
;; 语法
;; ----
;; (pi-async-bash-poll job on-update)
;;
;; 参数
;; ----
;; job : async-bash?；on-update : procedure? 或 #f。
;;
;; 返回值
;; ----
;; 'running，或 (done text is-error? clean-text)。输出缓冲为滚动
;; 尾窗：只保留尾部至多 100Ki 字符供清理/截断/节流比较（大于
;; 串行截断阈值 50KB/2000 行，正常输出与截断文案不受影响），
;; 总字节/行数流式累计，截断提示使用完整总行数而非尾窗行数；
;; 主进程退出后分批排空，读尽时保留真实退出码。仍有输出时可中止或超时。

(import (scheme base)
  (scheme time)
  (liii check)
  (liii let)
  (liii os)
  (liii string)
  (liii time)
  (liii subprocess)
  (liii go)
  (liii pi ai abort)
  (liii pi code core tools async-bash)
) ;import
(check-set-mode! 'report-failed)
(let ((job (pi-async-bash-start '(("command" . "echo poll-ok")) 10 (getcwd) #f)))
  (let loop
    ()
    (let ((result (pi-async-bash-poll job #f)))
      (if (eq? result 'running)
        (begin
          (sleep 0.01)
          (loop)
        ) ;begin
        (begin
          (check (car result) => 'done)
          (check (cadr result) => "poll-ok\n")
        ) ;begin
      ) ;if
    ) ;let
  ) ;let
  (pi-async-bash-close! job)
) ;let

;; 持续输出不能让读取循环饿死 deadline 检查。
(let* ((job (pi-async-bash-start '(("command"
                                    . "while true; do printf output; done"))
              0.1
              (getcwd)
              #f
            ) ;pi-async-bash-start
       ) ;job
       (started (current-jiffy))
      ) ;
  (sleep 0.15)
  (let ((result (pi-async-bash-poll job #f)))
    (check (car result) => 'done)
    (check-true (string-contains? (cadr result) "Command timed out"))
    (check-true
      (< (/ (- (current-jiffy) started) (jiffies-per-second)) 3)
    ) ;check-true
    ;; 有界尾窗回归：持续狂输出不落全文，clean-text 只保留尾部
    ;; ≤ 100Ki 字符（+ format-result 的截断文案），内存有界。
    (check-true (< (string-length (cadddr result)) (+ (* 100 1024) 512)))
    (check-true (string-contains? (cadddr result) "output"))
  ) ;let
  (pi-async-bash-close! job)
) ;let*

;; 尾窗丢弃历史后，截断提示仍采用完整输出的总行数。
(let* ((command "python3 -c \"for i in range(3000): print(f'{i:05d}' + 'x' * 60)\"")
       (job (pi-async-bash-start (list (cons "command" command)) 10 (getcwd) #f))
      ) ;
  (let loop
    ()
    (let ((result (pi-async-bash-poll job #f)))
      (if (eq? result 'running)
        (begin
          (sleep 0.01)
          (loop)
        ) ;begin
        (check-true (string-contains? (cadr result) "of 3000"))
      ) ;if
    ) ;let
  ) ;let
  (pi-async-bash-close! job)
) ;let*

;; 已退出的命令即使在 poll 时 abort 已被 arm，也应报告真实退出码，
;; 而非被误判为中止（回归：process-poll 先取退出码再判 abort/deadline）。
(let* ((ch (make-chan 1))
       (job (pi-async-bash-start '(("command" . "echo done-then-abort")) 10 (getcwd) #f)
       ) ;job
      ) ;
  ;; 等命令真正退出后再 arm abort 并 poll。
  (let loop
    ()
    (when (eq? (process-poll (pi-async-bash-proc job)) #f)
      (sleep 0.01)
      (loop)
    ) ;when
  ) ;let
  (pi-abort-arm-chan! ch)
  (chan-send! ch 'abort 0)
  (let ((result (pi-async-bash-poll job #f)))
    (check (car result) => 'done)
    (check (cadr result) => "done-then-abort\n")
    (check (caddr result) => #f)
  ) ;let
  (pi-async-bash-close! job)
  (pi-abort-reset!)
) ;let*

;; 回归：单次 poll 的读取配额（16×64KiB）不得丢失超出配额的输出。
;; seq 生成 200000 行 8 字符行（约 1.8MB，远超每轮 1MiB 配额）；
;; 修复前若子进程在首次 poll 前退出，退出后排空被 16 块配额截断，
;; 尾窗停在约 1MiB 处丢失末行；修复后 EOF 不消耗预算且退出后
;; 分批排空，尾窗必含最后一行、总行数为完整 200000。
(let ((job (pi-async-bash-start '(("command" . "seq 1 200000")) 30 (getcwd) #f)))
  (let loop
    ((i 0))
    (let ((result (pi-async-bash-poll job #f)))
      (if (eq? result 'running)
        (begin
          (sleep 0.01)
          (if (< i 3000) (loop (+ i 1)) (check-true '(job-settled-within-30s
                                                       . #f)))
        ) ;begin
        (begin
          (check (car result) => 'done)
          (check (caddr result) => #f)
          ;; 尾窗必须包含最后一行，而非停在退出前读到的 1MiB 处
          (check-true (string-contains? (cadddr result) "200000\n"))
          ;; 截断提示的总行数来自完整输出，不是被截断的配额量
          (check-true (string-contains? (cadr result) "of 200000"))
        ) ;begin
      ) ;if
    ) ;let
  ) ;let
  (pi-async-bash-close! job)
) ;let

;; 控制每次只从真实管道读一个字节，精确覆盖普通轮询 16 块和退出后 64 块的边界。

(define (with-byte-reads job abort-at body)
  (let* ((env (funclet pi-async-bash-poll))
         (read-chunk (let-ref env 'process-read))
         (ch (make-chan 1))
         (count 0)
        ) ;
    (define (read-byte proc)
      (let ((chunk (read-chunk proc :max-bytes 1)))
        (set! count (+ count 1))
        (when (and abort-at (= count abort-at))
          (chan-send! ch 'abort 0)
        ) ;when
        chunk
      ) ;let
    ) ;define
    (dynamic-wind (lambda () (pi-abort-arm-chan! ch) (let-set! env 'process-read read-byte))
      (lambda () (body (pi-async-bash-proc job)))
      (lambda ()
        (let-set! env 'process-read read-chunk)
        (pi-abort-reset!)
        (pi-async-bash-close! job)
      ) ;lambda
    ) ;dynamic-wind
  ) ;let*
) ;define

;; 第 17 块读完收到 abort，或第 80 块刚好用完配额且 deadline 已过。
;; 再多一个字节时必须先交回控制权，下一轮再读最后一字节。

(define (check-last-chunk size abort-at expired?)
  (let* ((output (make-string size #\x))
         (command (string-append "printf " output))
         (job (pi-async-bash-start (list (cons "command" command))
                (if expired? 0.001 10)
                (getcwd)
                #f
              ) ;pi-async-bash-start
         ) ;job
        ) ;
    (with-byte-reads job
      abort-at
      (lambda (proc)
        (check (process-wait proc 2000) => 0)
        (when expired?
          (sleep 0.01)
        ) ;when
        (when (> size 80)
          (check (pi-async-bash-poll job #f) => 'running)
        ) ;when
        (check (pi-async-bash-poll job #f) => (list 'done output #f output))
        (when abort-at
          (check-true (pi-aborted?))
        ) ;when
        (check (process-poll-io proc 0) => 'eof)
      ) ;lambda
    ) ;with-byte-reads
  ) ;let*
) ;define

(check-last-chunk 17 17 #f)
(check-last-chunk 80 #f #t)
(check-last-chunk 81 #f #f)

;; POSIX 上只把写入者放入后台。独立闹钟保证即使单次 poll 卡死，写入也会停止。

(define writer-command
  (string-append "python3 -c 'import os, signal\n"
    "signal.alarm(6)\n"
    "while True: os.write(1, b\"detached\" * 1024)' & exit 0"
  ) ;string-append
) ;define

;; 读端仍打开时，持续写入的进程必须已被清理。读完残留数据后在 1 秒内看到 EOF。

(define (writer-stopped? proc)
  (let ((limit (+ (current-jiffy) (jiffies-per-second))))
    (let loop
      ()
      (and (< (current-jiffy) limit)
        (case (process-poll-io proc 10)
              ((eof) #t)
              ((stdout both) (process-read proc) (loop))
              (else (loop))
        ) ;case
      ) ;and
    ) ;let
  ) ;let
) ;define

(define (check-background-writer abort-at)
  (let* ((job (pi-async-bash-start (list (cons "command" writer-command))
                (if abort-at 10 0.5)
                (getcwd)
                #f
              ) ;pi-async-bash-start
         ) ;job
         (started (current-jiffy))
        ) ;
    (with-byte-reads job
      abort-at
      (lambda (proc)
        (check (process-wait proc 2000) => 0)
        (check (process-poll proc) => 0)
        (check (process-poll-io proc 2000) => 'stdout)
        (let loop
          ()
          (let* ((result (pi-async-bash-poll job #f))
                 (elapsed (/ (- (current-jiffy) started) (jiffies-per-second)))
                ) ;
            (cond ((>= elapsed 3) (check-true (< elapsed 3)))
                  ((eq? result 'running) (sleep 0.01) (loop))
                  (else (check (car result) => 'done)
                    (check-true (caddr result))
                    (check-true (string-contains? (cadddr result) "detached"))
                    (check-true (string-contains? (cadr result)
                                  (if abort-at "Command aborted" "Command timed out")
                                ) ;string-contains?
                    ) ;check-true
                    (check-true (writer-stopped? proc))
                  ) ;else
            ) ;cond
          ) ;let*
        ) ;let
      ) ;lambda
    ) ;with-byte-reads
  ) ;let*
) ;define

(unless (os-windows?)
  (check-background-writer #f)
  (check-background-writer 17)
) ;unless

(check-report)
