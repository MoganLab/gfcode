;; bg-jobs-root
;; shell 域后台任务根目录：~/.gf/shell/jobs（gfsh 行为产物，与 agent 无关）。
;;
;; 语法
;; ----
;; (bg-jobs-root)
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; path 对象，位于 HOME（Windows 为 USERPROFILE）下的 .gf/shell/jobs；
;; HOME/USERPROFILE 缺失或为空时返回 #f。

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
    (let ((old-home (getenv "HOME")) (old-profile (getenv "USERPROFILE")))
      (dynamic-wind (lambda () (putenv "HOME" fake-home) (putenv "USERPROFILE" fake-home))
        (lambda ()
          (check (path->string (bg-jobs-root))
            =>
            (path->string (path-join fake-home ".gf" "shell" "jobs"))
          ) ;check

          ;; HOME/USERPROFILE 为空：返回 #f
          (putenv "HOME" "")
          (putenv "USERPROFILE" "")
          (check (bg-jobs-root) => #f)
        ) ;lambda
        (lambda ()
          (if old-home (putenv "HOME" old-home) (unsetenv "HOME"))
          (if old-profile (putenv "USERPROFILE" old-profile) (unsetenv "USERPROFILE"))
        ) ;lambda
      ) ;dynamic-wind
    ) ;let
  ) ;lambda
) ;with-temp-dir

(check-report)
