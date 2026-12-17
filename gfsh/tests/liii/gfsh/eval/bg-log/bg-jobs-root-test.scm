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
  (liii gfsh eval bg-log)
) ;import

(check-set-mode! 'report-failed)

(define %old-home (getenv "HOME"))

(define %old-profile (getenv "USERPROFILE"))

(define %fake-home
  (path->string
    (path-join (path-temp-dir)
      (string-append "gf-bg-root-test-" (number->string (getpid)))
    ) ;path-join
  ) ;path->string
) ;define
(putenv "HOME" %fake-home)
(putenv "USERPROFILE" %fake-home)

(check (path->string (bg-jobs-root))
  =>
  (path->string (path-join %fake-home ".gf" "shell" "jobs"))
) ;check

;; HOME/USERPROFILE 为空：返回 #f
(putenv "HOME" "")
(putenv "USERPROFILE" "")
(check (bg-jobs-root) => #f)

;; 还原环境
(if %old-home (putenv "HOME" %old-home) (unsetenv "HOME"))
(if %old-profile (putenv "USERPROFILE" %old-profile) (unsetenv "USERPROFILE"))

(check-report)
