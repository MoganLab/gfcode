;; eval-bg
;; 后台异步派生子进程，立即返回 0，不阻塞等待。
;;
;; 语法
;; ----
;; (eval-bg cmd opts ev)
;;
;; 参数
;; ----
;; cmd : list? 或 symbol?
;; 后台执行的命令节点（简单命令直接异步派生；组合子序列化为 stem 交给 gf sh 子进程）。
;; opts : list?
;; opts plist。
;; ev : procedure?
;; 公开的 sh-stem-eval，展开参数时作为回调。
;;
;; 返回值
;; -----
;; integer? 固定返回 0（不阻塞等待子进程）。
;; 副作用：向 *stderr* 打印 [bg] pid=<pid> log=<路径> 提示行；
;; 日志落盘 ~/.gf/shell/jobs/<YYYYMMDD>/<pid>.log，登记写入
;; GF_SESSION_DIR 目录的 jobs.json（无注入时兜底 shell 域根目录）；
;; 落盘不可用时降级 discard，不影响返回值；登记与日志落盘解耦，
;; 日志不可用（log 为 #f）时仍登记 pid/argv/cmd（log 列记 JSON false）。
;; 后台进程以 :detached #t 派生（驻留）：probe 终止不影响正式进程，
;; 回收通道是按登记 pid 显式 process-kill-tree。

(import (scheme base)
  (scheme file)
  (srfi srfi-1)
  (liii check)
  (liii os)
  (liii path)
  (liii json)
  (liii string)
  (liii time)
  (liii subprocess)
  (liii tempfile)
  (liii gfsh eval)
  (liii gfsh eval job)
) ;import

(check-set-mode! 'report-failed)

(define (read-jobs registry)
  (if (file-exists? registry)
    (let ((jobs (string->json (path-read-text registry))))
      (if (vector? jobs) jobs #())
    ) ;let
    #()
  ) ;if
) ;define

(define (kill-registered-jobs! . registries)
  (let ((pids '()))
    (for-each
      (lambda (registry)
        (let ((jobs (read-jobs registry)))
          (do ((i 0 (+ i 1)))
            ((= i (vector-length jobs)))
            (let ((pid (json-ref jobs i 0)))
              (when (and (integer? pid) (> pid 0) (not (memv pid pids)))
                (set! pids (cons pid pids))
                (guard (e (#t #f))
                  (process-kill-tree pid :timeout 0)
                ) ;guard
              ) ;when
            ) ;let
          ) ;do
        ) ;let
      ) ;lambda
      registries
    ) ;for-each
  ) ;let
) ;define

(with-temp-dir
  (lambda (test-home)
    (let* ((registry (path->string (path-join test-home ".gf" "shell" "jobs" "jobs.json")))
           (sdir (path->string (path-join test-home "session-nolog")))
           (sfile (path->string (path-join sdir "jobs.json")))
           (old-home (getenv "HOME"))
           (old-profile (getenv "USERPROFILE"))
           (old-sdir (getenv "GF_SESSION_DIR"))
           (old-sfile (getenv "GF_SESSION_JOBS_FILE"))
           (extra-proc #f)
          ) ;
      (dynamic-wind (lambda ()
                      (putenv "HOME" test-home)
                      (putenv "USERPROFILE" test-home)
                      (unsetenv "GF_SESSION_DIR")
                      (unsetenv "GF_SESSION_JOBS_FILE")
                    ) ;lambda
        (lambda ()
          ;; 简单命令后台派生：立即返回 0
          (check (eval-bg '(true) '() sh-stem-eval) => 0)

          ;; echo 后台派生：立即返回 0
          (check (eval-bg '(echo "bg") '() sh-stem-eval) => 0)

          ;; 组合子后台：序列化为 gf sh 子进程，仍返回 0
          (check (eval-bg '(sh-and (true) (true)) '() sh-stem-eval) => 0)

          ;; 非命令节点报错
          (check-catch 'value-error (eval-bg "not-a-node" '() sh-stem-eval))

          ;; 日志落盘与登记：后台 echo 的输出写入
          ;; ~/.gf/shell/jobs/<date>/<pid>.log，jobs.json 登记 pid/argv/log。
          (check (eval-bg '(echo "bg-log-probe") '() sh-stem-eval) => 0)
          (sleep 0.5)

          (let ((jobs (read-jobs registry)))
            (check (vector? jobs) => #t)
            (check (>= (vector-length jobs) 1) => #t)
            (let ((log #f))
              (do ((i 0 (+ i 1)))
                ((= i (vector-length jobs)))
                (when (equal? (json-ref jobs i 4) "echo bg-log-probe")
                  (set! log (json-ref jobs i 3))
                ) ;when
              ) ;do
              (check (and log (file-exists? log)) => #t)
              ;; Windows 文本模式端口可能写入 CRLF，只断言内容行
              (check (string-contains? (path-read-text log) "bg-log-probe") => #t)
            ) ;let
          ) ;let

          ;; detached 登记回归：长任务后台派生后，显式按登记 pid 调 subprocess 的
          ;; kill-tree 可清理（会话退出清理通道）。
          (check (eval-bg '(python3 "-c" "import time; time.sleep(30)") '() sh-stem-eval)
            =>
            0
          ) ;check
          (sleep 0.5)
          (let* ((jobs (read-jobs registry))
                 (detached-pid (json-ref jobs (- (vector-length jobs) 1) 0))
                ) ;
            (check (integer? detached-pid) => #t)
            (gc)
            (check (process-kill-tree detached-pid :timeout 0) => #t)
          ) ;let*

          ;; 组合子后台：登记的可读命令名是 bash 文本（含 &），不暴露
          ;; gf sh + write 序列化的 stem。
          (check (eval-bg '(sh-and (true) (true)) '() sh-stem-eval) => 0)
          (sleep 0.3)
          (let* ((jobs (read-jobs registry)) (last (- (vector-length jobs) 1)))
            (check (json-ref jobs last 4) => "true && true")
            (check (json-ref jobs last 2 0) => "gf")
          ) ;let*

          ;; 日志不可用（HOME/USERPROFILE 置空 → bg-alloc-log 返回 #f）时仍须登记：
          ;; 进程照常 detached 派生，log 列为 JSON false，pid 与可读命令名仍写入
          ;; session 登记表。
          (set! extra-proc
            (process-spawn '("python3" "-c" "import time; time.sleep(30)")
              :detached #t
              :stdin    'null
              :stdout   'discard
              :stderr   'discard
            ) ;process-spawn
          ) ;set!
          (path-mkdir sdir :parents #t :exist-ok #t)
          (putenv "GF_SESSION_JOBS_FILE" sfile)
          (putenv "HOME" "")
          (putenv "USERPROFILE" "")
          (check (eval-bg '(python3 "-c" "import time; time.sleep(30)") '() sh-stem-eval)
            =>
            0
          ) ;check
          (sleep 0.5)
          (check (file-exists? sfile) => #t)
          (let* ((jobs (read-jobs sfile))
                 (last (- (vector-length jobs) 1))
                 (pid (json-ref jobs last 0))
                ) ;
            (check (>= (vector-length jobs) 1) => #t)
            (check (integer? pid) => #t)
            (check (json-ref jobs last 4) => "python3 -c \"import time; time.sleep(30)\"")
            (check (process-kill-tree pid :timeout 0) => #t)
          ) ;let*

          ;; 参数个数错误
          (check-catch 'wrong-number-of-args (eval-bg '(true) '()))
          (check-catch 'wrong-number-of-args (eval-bg '(true) '() sh-stem-eval #f))
        ) ;lambda
        (lambda ()
          (kill-registered-jobs! registry sfile)
          (when extra-proc
            (process-kill-tree extra-proc :timeout 0)
            (process-close extra-proc)
          ) ;when
          (if old-home (putenv "HOME" old-home) (unsetenv "HOME"))
          (if old-profile (putenv "USERPROFILE" old-profile) (unsetenv "USERPROFILE"))
          (if old-sdir (putenv "GF_SESSION_DIR" old-sdir) (unsetenv "GF_SESSION_DIR"))
          (if old-sfile
            (putenv "GF_SESSION_JOBS_FILE" old-sfile)
            (unsetenv "GF_SESSION_JOBS_FILE")
          ) ;if
        ) ;lambda
      ) ;dynamic-wind
    ) ;let*
  ) ;lambda
) ;with-temp-dir

(check-report)
