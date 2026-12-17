;; pi-app-cleanup-bg-jobs!
;; 退出时清理本会话后台任务：读取 GF_SESSION_DIR 下的 jobs.json，对仍存活的
;; pid 调 process-kill-tree 回收，并在标准终端显示被清理的 pid 与 argv。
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
  (liii tui)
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

;; 恢复原 GF_SESSION_DIR
(if %old-sdir (putenv "GF_SESSION_DIR" %old-sdir) (unsetenv "GF_SESSION_DIR"))
(if %old-sfile
  (putenv "GF_SESSION_JOBS_FILE" %old-sfile)
  (unsetenv "GF_SESSION_JOBS_FILE")
) ;if

(check-report)
