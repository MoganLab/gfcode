;; bg-jobs-file
;; 后台任务登记表路径：登记归 session，GF_SESSION_DIR 注入的 session 目录下
;; jobs.json 优先（每 session 唯一）；无注入时兜底 ~/.gf/shell/jobs/jobs.json。
;;
;; 语法
;; ----
;; (bg-jobs-file)
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; string：登记表路径。GF_SESSION_DIR 非空时为 <GF_SESSION_DIR>/jobs.json，
;; 否则为 <bg-jobs-root>/jobs.json；root 也不可用时返回 #f。

(import (scheme base)
  (liii check)
  (liii os)
  (liii path)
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
      (dynamic-wind (lambda ()
                      (putenv "HOME" fake-home)
                      (putenv "USERPROFILE" fake-home)
                      (unsetenv "GF_SESSION_DIR")
                      (unsetenv "GF_SESSION_JOBS_FILE")
                    ) ;lambda
        (lambda ()
          ;; 无 GF_SESSION_DIR：兜底到 shell 域根目录
          (check (bg-jobs-file) => (path->string (path-join (bg-jobs-root) "jobs.json")))

          ;; GF_SESSION_DIR 注入：登记表随 session 目录
          (putenv "GF_SESSION_DIR" (path->string (path-join fake-home "session-a")))
          (check (bg-jobs-file)
            =>
            (path->string (path-join fake-home "session-a" "jobs.json"))
          ) ;check

          ;; 空字符串视为未注入
          (putenv "GF_SESSION_DIR" "")
          (check (bg-jobs-file) => (path->string (path-join (bg-jobs-root) "jobs.json")))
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
