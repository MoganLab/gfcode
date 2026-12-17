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
  (liii check)
  (liii os)
  (liii path)
  (liii json)
  (liii string)
  (liii time)
  (liii either)
  (liii subprocess)
  (liii gfsh eval)
  (liii gfsh eval job)
) ;import

(check-set-mode! 'report-failed)

;; 简单命令后台派生：立即返回 0
(check (eval-bg '(true) '() sh-stem-eval) => 0)

;; echo 后台派生：立即返回 0
(check (eval-bg '(echo "bg") '() sh-stem-eval) => 0)

;; 组合子后台：序列化为 gf sh 子进程，仍返回 0
(check (eval-bg '(sh-and (true) (true)) '() sh-stem-eval) => 0)

;; 非命令节点报错
(check-catch 'value-error (eval-bg "not-a-node" '() sh-stem-eval))

;; 日志落盘与登记：隔离 HOME/USERPROFILE 到临时目录后，
;; 后台 echo 的输出写入 ~/.gf/shell/jobs/<date>/<pid>.log，
;; jobs.json 登记 pid/argv/log（GF_SESSION_JOBS_FILE / GF_SESSION_DIR
;; 均未注入时兜底 shell 域）。

(define %bg-test-home
  (path->string
    (path-join (path-temp-dir)
      (string-append "gf-eval-bg-test-" (number->string (getpid)))
    ) ;path-join
  ) ;path->string
) ;define

(define %bg-old-home (getenv "HOME"))

(define %bg-old-profile (getenv "USERPROFILE"))

(define %bg-old-sdir (getenv "GF_SESSION_DIR"))

(define %bg-old-sfile (getenv "GF_SESSION_JOBS_FILE"))
(path-mkdir (path %bg-test-home) :parents #t :exist-ok #t)
(putenv "HOME" %bg-test-home)
(putenv "USERPROFILE" %bg-test-home)
(unsetenv "GF_SESSION_DIR")
(unsetenv "GF_SESSION_JOBS_FILE")

(check (eval-bg '(echo "bg-log-probe") '() sh-stem-eval) => 0)
(sleep 0.5)

(let* ((registry (path->string (path-join %bg-test-home ".gf" "shell" "jobs" "jobs.json"))
       ) ;registry
       (jobs (and (file-exists? registry) (string->json (path-read-text registry))))
      ) ;
  (check (vector? jobs) => #t)
  (check (>= (vector-length jobs) 1) => #t)
  (let ((log (json-ref jobs 0 3)))
    (check (file-exists? log) => #t)
    ;; Windows 文本模式端口可能写入 CRLF，只断言内容行
    (check (string-contains? (path-read-text log) "bg-log-probe") => #t)
  ) ;let
  ;; 可读命令名：原始 stem 逆向为 bash 文本，不是实际 argv
  (check (json-ref jobs 0 4) => "echo bg-log-probe")
) ;let*

;; detached 驻留回归：长任务后台派生后仍存活（probe terminate 不得
;; 连坐正式进程），显式按登记 pid kill-tree 可清理（会话退出清理通道）。

(define (%pid-alive? pid)
  (if (os-windows?)
    (let* ((r
             (run-either (list "tasklist"
                           "/FI"
                           (string-append "PID eq " (number->string pid))
                           "/NH"
                           "/FO"
                           "CSV"
                         ) ;list
               :stdout  'capture
               :stderr  'discard
               :timeout 5
             ) ;run-either
           ) ;r
           (out (if (either-right? r) (to-right r) ""))
          ) ;
      (string-contains? out (number->string pid))
    ) ;let*
    (=
      (run (list "sh" "-c" (string-append "kill -0 " (number->string pid)))
        :stdout  'discard
        :stderr  'discard
        :timeout 5
      ) ;run
      0
    ) ;=
  ) ;if
) ;define

(check (eval-bg '(python3 "-c" "import time; time.sleep(30)") '() sh-stem-eval)
  =>
  0
) ;check
(sleep 0.5)

(define %bg-detached-pid
  (let* ((registry (path->string (path-join %bg-test-home ".gf" "shell" "jobs" "jobs.json"))
         ) ;registry
         (jobs (string->json (path-read-text registry)))
        ) ;
    (json-ref jobs (- (vector-length jobs) 1) 0)
  ) ;let*
) ;define

(check (integer? %bg-detached-pid) => #t)
(gc)
(check (%pid-alive? %bg-detached-pid) => #t)
(check (process-kill-tree %bg-detached-pid) => #t)

;; 组合子后台：登记的可读命令名是 bash 文本（含 &），不暴露
;; gf sh + write 序列化的 stem。
(check (eval-bg '(sh-and (true) (true)) '() sh-stem-eval) => 0)
(sleep 0.3)
(let* ((registry (path->string (path-join %bg-test-home ".gf" "shell" "jobs" "jobs.json"))
       ) ;registry
       (jobs (string->json (path-read-text registry)))
       (last (- (vector-length jobs) 1))
      ) ;
  (check (json-ref jobs last 4) => "true && true")
  (check (json-ref jobs last 2 0) => "gf")
) ;let*

;; 日志不可用（HOME/USERPROFILE 置空 → bg-alloc-log 返回 #f）时仍须登记：
;; 进程照常 detached 派生，若不登记就成了无人跟踪的孤儿。此时 log 列
;; 为 JSON false，pid 与可读命令名仍写入 session 登记表。
(let* ((sdir (path->string (path-join %bg-test-home "session-nolog")))
       (sfile (path->string (path-join sdir "jobs.json")))
       (proc (process-spawn '("python3" "-c" "import time; time.sleep(30)")
               :detached #t
               :stdin    'null
               :stdout   'discard
               :stderr   'discard
             ) ;process-spawn
       ) ;proc
      ) ;
  (path-mkdir sdir :parents #t :exist-ok #t)
  (putenv "GF_SESSION_JOBS_FILE" sfile)
  (putenv "HOME" "")
  (putenv "USERPROFILE" "")
  (check (eval-bg '(python3 "-c" "import time; time.sleep(30)") '() sh-stem-eval) => 0)
  (sleep 0.5)
  (check (file-exists? sfile) => #t)
  (let* ((jobs (string->json (path-read-text sfile)))
         (last (- (vector-length jobs) 1))
         (pid (json-ref jobs last 0))
        ) ;
    (check (>= (vector-length jobs) 1) => #t)
    (check (integer? pid) => #t)
    (check (%pid-alive? pid) => #t)
    (check (json-ref jobs last 4) => "python3 -c \"import time; time.sleep(30)\"")
    (check (process-kill-tree pid) => #t)
  ) ;let*
  (process-kill-tree proc)
  (process-close proc)
) ;let*

;; 还原环境
(if %bg-old-home (putenv "HOME" %bg-old-home) (unsetenv "HOME"))
(if %bg-old-profile
  (putenv "USERPROFILE" %bg-old-profile)
  (unsetenv "USERPROFILE")
) ;if
(if %bg-old-sdir
  (putenv "GF_SESSION_DIR" %bg-old-sdir)
  (unsetenv "GF_SESSION_DIR")
) ;if
(if %bg-old-sfile
  (putenv "GF_SESSION_JOBS_FILE" %bg-old-sfile)
  (unsetenv "GF_SESSION_JOBS_FILE")
) ;if

;; 参数个数错误
(check-catch 'wrong-number-of-args (eval-bg '(true) '()))
(check-catch 'wrong-number-of-args (eval-bg '(true) '() sh-stem-eval #f))

(check-report)
