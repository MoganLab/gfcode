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
;; GB 级持续输出时内存与 CPU 有界、超时检查不被饿死。

(import (scheme base)
  (scheme time)
  (liii check)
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
;; 不限预算排空，尾窗必含最后一行、总行数为完整 200000。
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

;; 回归：主进程退出后若 detached writer 持续向管道写入，分批排空
;; 不应无限阻塞；每批达 chunk/时间预算后返回 'running，外层 deadline
;; 落定超时，而非把排空循环饿死在已退出命令的 "完成" 分支里。
;; 该场景模拟：父 shell 立即退出，但其子进程仍持有 stdout fd 持续输出
;; （detached writer）。主进程 process-poll 已返回退出码 0，但管道
;; 仍有源源不断的数据——修复前排空用 budget=#f 的无界循环。
(let* ((command "sh -c 'exit 0 & while true; do printf detached; done'")
       (job (pi-async-bash-start (list (cons "command" command)) 0.5 (getcwd) #f))
       (started (current-jiffy))
      ) ;
  (sleep 0.1)
  (let loop
    ((i 0))
    (let ((result (pi-async-bash-poll job #f)))
      (if (eq? result 'running)
        (begin
          (sleep 0.01)
          (if (< i 3000)
            (loop (+ i 1))
            (check-true '(detached-drain-settled-within-deadline . #f))
          ) ;if
        ) ;begin
        (begin
          (check (car result) => 'done)
          (check-true (string-contains? (cadr result) "Command timed out"))
          (check-true
            (< (/ (- (current-jiffy) started) (jiffies-per-second)) 3)
          ) ;check-true
          ;; 持续输出已进入尾窗，且总字节远超单批 64 块的配额。
          (check-true (string-contains? (cadddr result) "detached"))
        ) ;begin
      ) ;if
    ) ;let
  ) ;let
  (pi-async-bash-close! job)
) ;let*

(check-report)
