;; bg-register-job!
;; 向登记表追加一条后台任务记录：#(pid started argv log cmd)。
;; 首次调用创建 jobs.json（含中间目录），后续调用追加、不丢旧条目。
;;
;; 语法
;; ----
;; (bg-register-job! pid argv log)
;; (bg-register-job! pid argv log cmd)
;;
;; 参数
;; ----
;; pid : integer?
;; 后台子进程 pid。
;; argv : list?
;; 完整命令参数表（string 列表），登记为 JSON 数组。
;; log : string? 或 #f
;; 日志文件路径；日志落盘不可用时传 #f，登记为 JSON false（登记与日志
;; 落盘解耦：无日志仍须登记，否则后台进程无人跟踪）。
;; cmd : string?，可选
;; 可读命令名（bash 文本），供退出清理展示；缺省时用 argv 空格连接。
;;
;; 返回值
;; ----
;; #t 登记成功；#f 登记失败（登记表不可用或写入出错，静默不抛异常，
;; 不影响后台派生本身）。started 为 ISO-8601 时间戳，防 pid 复用误杀。

(import (scheme base)
  (liii check)
  (liii os)
  (liii path)
  (liii json)
  (liii tempfile)
  (liii gfsh eval bg-log)
) ;import

(check-set-mode! 'report-failed)

(with-temp-dir
  (lambda (fake-home)
    (let ((old-home (getenv "HOME"))
          (old-profile (getenv "USERPROFILE"))
          (old-sdir (getenv "GF_SESSION_DIR"))
          (old-sfile (getenv "GF_SESSION_JOBS_FILE"))
         ) ;
      (dynamic-wind
        (lambda ()
          (putenv "HOME" fake-home)
          (putenv "USERPROFILE" fake-home)
          (unsetenv "GF_SESSION_JOBS_FILE")
          (putenv "GF_SESSION_DIR" (path->string (path-join fake-home "session-reg")))
        ) ;lambda
        (lambda ()
          ;; 首次登记：创建 jobs.json，条目为 #(pid started argv log cmd)
          (let ((log (path->string (path-join fake-home "gf-bg-reg-4242.log"))))
            (check (bg-register-job! 5151 (list "echo" "hi") log "echo hi") => #t)
            (let ((jobs (string->json (path-read-text (bg-jobs-file)))))
              (check (vector? jobs) => #t)
              (check (vector-length jobs) => 1)
              (check (json-ref jobs 0 0) => 5151)
              (check (json-ref jobs 0 2 0) => "echo")
              (check (json-ref jobs 0 3) => log)
              (check (json-ref jobs 0 4) => "echo hi")
            ) ;let
          ) ;let

          ;; 追加登记：数组增长，不丢旧条目；省略 cmd 时降级为 argv 空格连接
          (let ((log (path->string (path-join fake-home "gf-bg-reg-5152.log"))))
            (check (bg-register-job! 5152 (list "true") log) => #t)
          ) ;let
          (let ((jobs (string->json (path-read-text (bg-jobs-file)))))
            (check (vector-length jobs) => 2)
            (check (json-ref jobs 1 0) => 5152)
            (check (json-ref jobs 1 4) => "true")
          ) ;let

          ;; log 为 #f（日志落盘不可用）：仍登记成功，log 列记 JSON false，
          ;; pid / argv / cmd 不受影响（退出清理靠 pid，不靠日志）。
          (check (bg-register-job! 5153 (list "sleep" "30") #f "sleep 30") => #t)
          (let ((jobs (string->json (path-read-text (bg-jobs-file)))))
            (check (vector-length jobs) => 3)
            (check (json-ref jobs 2 0) => 5153)
            (check (json-ref jobs 2 3) => #f)
            (check (json-ref jobs 2 4) => "sleep 30")
          ) ;let

          ;; 登记表不可用（无 session 注入且 root 不可用）：静默返回 #f
          (unsetenv "GF_SESSION_DIR")
          (putenv "HOME" "")
          (putenv "USERPROFILE" "")
          (check (bg-register-job! 1 (list "true") "x.log") => #f)
        ) ;lambda
        (lambda ()
          (if old-home (putenv "HOME" old-home) (unsetenv "HOME"))
          (if old-profile (putenv "USERPROFILE" old-profile) (unsetenv "USERPROFILE"))
          (if old-sdir (putenv "GF_SESSION_DIR" old-sdir) (unsetenv "GF_SESSION_DIR"))
          (if old-sfile
            (putenv "GF_SESSION_JOBS_FILE" old-sfile)
            (unsetenv "GF_SESSION_JOBS_FILE")
          ) ;if
        ) ;lambda
      ) ;dynamic-wind
    ) ;let
  ) ;lambda
) ;with-temp-dir

(check-report)
