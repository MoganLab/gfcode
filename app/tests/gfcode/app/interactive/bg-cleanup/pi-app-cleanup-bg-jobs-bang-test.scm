;; pi-app-cleanup-bg-jobs!
;; 退出时清理本会话后台任务：读取本对话登记表（GF_SESSION_JOBS_FILE 优先，
;; 退而求 GF_SESSION_DIR 下的 jobs.json），对仍存活的 pid 调
;; process-kill-tree 回收，并在标准终端显示被清理的 pid 与登记的命令文本
;; （旧版登记降级为 argv 空格连接；argv 非数组时降级为占位串）。
;;
;; 语法
;; ----
;; (pi-app-cleanup-bg-jobs! term)
;;
;; 参数
;; ----
;; term : terminal?
;; 交互式终端（标准终端才显示清理列表，虚拟终端静默）。
;;
;; 返回值
;; ----
;; unspecified
;; 任何异常都被捕获（退出清理不影响进程退出）。

(import (scheme base)
  (scheme file)
  (liii os)
  (liii path)
  (liii json)
  (liii check)
  (liii string)
  (liii time)
  (liii tui)
  (liii subprocess)
  (gfcode app interactive bg-cleanup)
) ;import

(check-set-mode! 'report-failed)

(define %term (make-virtual-terminal :width 80 :height 24))

;; 执行不抛异常即视为通过：catch 捕获到异常返回 'raised，正常返回 'ok

(define (%no-raise thunk)
  (catch #t (lambda () (thunk) 'ok) (lambda args 'raised))
) ;define

;; 记录原 GF_SESSION_DIR 以便恢复

(define %old-sdir (getenv "GF_SESSION_DIR"))

(define %old-sfile (getenv "GF_SESSION_JOBS_FILE"))

;; 1. 无 GF_SESSION_JOBS_FILE / GF_SESSION_DIR（会话上下文缺失）：
;; 不抛错，静默返回
(unsetenv "GF_SESSION_DIR")
(unsetenv "GF_SESSION_JOBS_FILE")
(check (%no-raise (lambda () (pi-app-cleanup-bg-jobs! %term))) => 'ok)

;; 2. GF_SESSION_DIR 指向目录但 jobs.json 不存在：不抛错
(let ((dir (path->string (path-join (os-temp-dir) "gf-bg-cleanup-nofile"))))
  (path-mkdir dir :parents #t :exist-ok #t)
  (putenv "GF_SESSION_DIR" dir)
  (check-true
    (not (file-exists? (path->string (path-join dir "jobs.json"))))
  ) ;check-true
  (check (%no-raise (lambda () (pi-app-cleanup-bg-jobs! %term))) => 'ok)
) ;let

;; 3. jobs.json 为空数组：无存活项，不杀进程、不抛错
(let ((dir (path->string (path-join (os-temp-dir) "gf-bg-cleanup-empty"))))
  (path-mkdir dir :parents #t :exist-ok #t)
  (putenv "GF_SESSION_DIR" dir)
  (call-with-output-file (path->string (path-join dir "jobs.json"))
    (lambda (p) (write-string "[]" p))
  ) ;call-with-output-file
  (check (%no-raise (lambda () (pi-app-cleanup-bg-jobs! %term))) => 'ok)
) ;let

;; 4. jobs.json 含一条已不存在的 pid：存活探测返回 #f，不显示、不抛错
(let ((dir (path->string (path-join (os-temp-dir) "gf-bg-cleanup-dead"))))
  (path-mkdir dir :parents #t :exist-ok #t)
  (putenv "GF_SESSION_DIR" dir)
  (call-with-output-file (path->string (path-join dir "jobs.json"))
    (lambda (p)
      (write-string
        (json->string (vector (vector 999999 "2026-12-17T00:00:00" (vector "true") "/dev/null"))
        ) ;json->string
        p
      ) ;write-string
    ) ;lambda
  ) ;call-with-output-file
  (check (%no-raise (lambda () (pi-app-cleanup-bg-jobs! %term))) => 'ok)
) ;let

;; 5. pid 为 0 / 负数 / 浮点：不得进入存活探测与回收。
;; POSIX 下 kill -0 0 / -1 会成功（分别指向调用方自身进程组、全部可信号
;; 进程），若按存活处理就会对自身进程组广播信号——本进程能跑完断言即
;; 证明这些 pid 被跳过。标准终端 + 字符串端口用于断言无任何清理输出。

(define (%write-jobs! file jobs)
  (call-with-output-file file (lambda (p) (write-string (json->string jobs) p)))
) ;define

(define (%cleanup-output jobs)
  (let* ((dir (path->string (path-join (os-temp-dir) "gf-bg-cleanup-badpid")))
         (file (path->string (path-join dir "jobs.json")))
         (port (open-output-string))
         (term (make-standard-terminal :output-port port :detect-size-fn (lambda () '(80
                                                                                      24)))
         ) ;term
        ) ;
    (path-mkdir dir :parents #t :exist-ok #t)
    (putenv "GF_SESSION_JOBS_FILE" file)
    (%write-jobs! file jobs)
    (check (%no-raise (lambda () (pi-app-cleanup-bg-jobs! term))) => 'ok)
    (get-output-string port)
  ) ;let*
) ;define

;; 非法 pid 不得产生任何逐项输出（header 只看登记项非空，与 pid 合法性无关）

(define (%has-item-output? out)
  (or (string-contains out "check ")
    (string-contains out "kill  ")
    (string-contains out "done  ")
  ) ;or
) ;define

(let ((argv (vector "python3" "-c" "pass")))
  ;; 0：POSIX 进程组语义（自身进程组），必须跳过
  (check
    (%has-item-output? (%cleanup-output (vector (vector 0 "2026-12-17T00:00:00" argv "x.log" "sleep")))
    ) ;%has-item-output?
    =>
    #f
  ) ;check
  ;; -1：POSIX 全部可信号进程，必须跳过
  (check
    (%has-item-output? (%cleanup-output (vector (vector -1 "2026-12-17T00:00:00" argv "x.log" "sleep"))
                       ) ;%cleanup-output
    ) ;%has-item-output?
    =>
    #f
  ) ;check
  ;; 浮点 pid：process-kill-tree 契约是 positive integer，跳过
  (check
    (%has-item-output? (%cleanup-output (vector (vector 3.14 "2026-12-17T00:00:00" argv "x.log" "sleep"))
                       ) ;%cleanup-output
    ) ;%has-item-output?
    =>
    #f
  ) ;check
) ;let

;; 6. 正整数存活 pid：正常回收并输出 check / kill / done
(let* ((dir (path->string (path-join (os-temp-dir) "gf-bg-cleanup-live")))
       (file (path->string (path-join dir "jobs.json")))
       (port (open-output-string))
       (term (make-standard-terminal :output-port port :detect-size-fn (lambda () '(80
                                                                                    24)))
       ) ;term
       (proc (process-spawn '("python3" "-c" "import time; time.sleep(30)")
               :detached #t
               :stdin    'null
               :stdout   'discard
               :stderr   'discard
             ) ;process-spawn
       ) ;proc
       (pid (process-pid proc))
      ) ;
  (path-mkdir dir :parents #t :exist-ok #t)
  (putenv "GF_SESSION_JOBS_FILE" file)
  (%write-jobs! file
    (vector (vector pid
              "2026-12-17T00:00:00"
              (vector "python3" "-c" "pass")
              "x.log"
              "sleep 30"
            ) ;vector
    ) ;vector
  ) ;%write-jobs!
  (check (%no-raise (lambda () (pi-app-cleanup-bg-jobs! term))) => 'ok)
  (process-wait proc 3000)
  (check (process-alive? proc) => #f)
  (let ((out (get-output-string port)))
    (check-true (string-contains out "Killing background jobs:"))
    (check-true (string-contains out (string-append "check " (number->string pid))))
    (check-true (string-contains out "sleep 30"))
    (check-true (string-contains out (string-append "done  " (number->string pid))))
  ) ;let
  (process-close proc)
) ;let*

;; 7. 畸形登记项（非数组 / 短条目）不得中断后续条目的回收：
;; 数字、字符串、对象、长度 < 3 的短数组均应跳过，最后的存活 pid 仍被回收。
(let* ((dir (path->string (path-join (os-temp-dir) "gf-bg-cleanup-badentry")))
       (file (path->string (path-join dir "jobs.json")))
       (port (open-output-string))
       (term (make-standard-terminal :output-port port :detect-size-fn (lambda () '(80
                                                                                    24)))
       ) ;term
       (proc (process-spawn '("python3" "-c" "import time; time.sleep(30)")
               :detached #t
               :stdin    'null
               :stdout   'discard
               :stderr   'discard
             ) ;process-spawn
       ) ;proc
       (pid (process-pid proc))
      ) ;
  (path-mkdir dir :parents #t :exist-ok #t)
  (putenv "GF_SESSION_JOBS_FILE" file)
  (%write-jobs! file
    (vector 42
      "oops"
      '((pid . 1))
      (vector 7 "2026-12-17T00:00:00")
      (vector pid
        "2026-12-17T00:00:00"
        (vector "python3" "-c" "pass")
        "x.log"
        "sleep 30"
      ) ;vector
    ) ;vector
  ) ;%write-jobs!
  (check (%no-raise (lambda () (pi-app-cleanup-bg-jobs! term))) => 'ok)
  (process-wait proc 3000)
  (check (process-alive? proc) => #f)
  (let ((out (get-output-string port)))
    (check-true (string-contains out (string-append "done  " (number->string pid))))
    ;; 畸形项不得产生逐项输出
    (check-true (not (string-contains out "check 42")))
    (check-true (not (string-contains out "check 7")))
  ) ;let
  (process-close proc)
) ;let*

;; 8. 合法 pid + 非数组 argv（登记被截断/手写）：argv 仅用于展示，进程仍须
;; 被回收，展示降级为占位串（不得因展示信息缺失而漏杀）。
(let* ((dir (path->string (path-join (os-temp-dir) "gf-bg-cleanup-badargv")))
       (file (path->string (path-join dir "jobs.json")))
       (port (open-output-string))
       (term (make-standard-terminal :output-port port :detect-size-fn (lambda () '(80
                                                                                    24)))
       ) ;term
       (proc (process-spawn '("python3" "-c" "import time; time.sleep(30)")
               :detached #t
               :stdin    'null
               :stdout   'discard
               :stderr   'discard
             ) ;process-spawn
       ) ;proc
       (pid (process-pid proc))
      ) ;
  (path-mkdir dir :parents #t :exist-ok #t)
  (putenv "GF_SESSION_JOBS_FILE" file)
  ;; 第 3 列 argv 为字符串（非数组），且无第 5 列 cmd
  (%write-jobs! file
    (vector (vector pid "2026-12-17T00:00:00" "python3 -c pass" "x.log"))
  ) ;%write-jobs!
  (check (%no-raise (lambda () (pi-app-cleanup-bg-jobs! term))) => 'ok)
  (process-wait proc 3000)
  (check (process-alive? proc) => #f)
  (let ((out (get-output-string port)))
    (check-true (string-contains out (string-append "done  " (number->string pid))))
    (check-true (string-contains out "<argv unavailable>"))
  ) ;let
  (process-close proc)
) ;let*

;; 9. inexact 整数 pid（integer? 为 #t 但 exact? 为 #f）：必须跳过，不得回收。
;; 3.14 这类值 integer? 本就为 #f，覆盖不到 exact? 子句；这里把真实存活子进程
;; 的 pid 写成 inexact：守卫生效时进程保持存活且无逐项输出，守卫失效时进程会
;; 被回收并产生逐项输出。
(let* ((dir (path->string (path-join (os-temp-dir) "gf-bg-cleanup-inexactpid")))
       (file (path->string (path-join dir "jobs.json")))
       (port (open-output-string))
       (term (make-standard-terminal :output-port port :detect-size-fn (lambda () '(80
                                                                                    24)))
       ) ;term
       (proc (process-spawn '("python3" "-c" "import time; time.sleep(30)")
               :detached #t
               :stdin    'null
               :stdout   'discard
               :stderr   'discard
             ) ;process-spawn
       ) ;proc
       (pid (process-pid proc))
      ) ;
  (path-mkdir dir :parents #t :exist-ok #t)
  (putenv "GF_SESSION_JOBS_FILE" file)
  (%write-jobs! file
    (vector (vector (exact->inexact pid)
              "2026-12-17T00:00:00"
              (vector "python3" "-c" "pass")
              "x.log"
              "sleep 30"
            ) ;vector
    ) ;vector
  ) ;%write-jobs!
  ;; 前提：写入 jobs.json 再读回后 pid 仍是 inexact 整数
  (let* ((back (call-with-input-file file (lambda (p) (read-json p))))
         (back-pid (vector-ref (vector-ref back 0) 0))
        ) ;
    (check-true (integer? back-pid))
    (check-true (not (exact? back-pid)))
  ) ;let*
  (check (%no-raise (lambda () (pi-app-cleanup-bg-jobs! term))) => 'ok)
  (check-true (not (%has-item-output? (get-output-string port))))
  ;; 进程不得被回收
  (check-true (process-alive? proc))
  ;; 清理本用例自建进程
  (process-kill-tree proc)
  (process-close proc)
) ;let*

;; 恢复原 GF_SESSION_DIR
(if %old-sdir (putenv "GF_SESSION_DIR" %old-sdir) (unsetenv "GF_SESSION_DIR"))
(if %old-sfile
  (putenv "GF_SESSION_JOBS_FILE" %old-sfile)
  (unsetenv "GF_SESSION_JOBS_FILE")
) ;if

(check-report)
