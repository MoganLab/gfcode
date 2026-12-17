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
;; 落盘不可用时降级 discard，不影响返回值。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii os)
  (liii path)
  (liii json)
  (liii string)
  (liii time)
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
;; jobs.json 登记 pid/argv/log（GF_SESSION_DIR 未注入时兜底 shell 域）。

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
(path-mkdir (path %bg-test-home) :parents #t :exist-ok #t)
(putenv "HOME" %bg-test-home)
(putenv "USERPROFILE" %bg-test-home)
(unsetenv "GF_SESSION_DIR")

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

;; 参数个数错误
(check-catch 'wrong-number-of-args (eval-bg '(true) '()))
(check-catch 'wrong-number-of-args (eval-bg '(true) '() sh-stem-eval #f))

(check-report)
