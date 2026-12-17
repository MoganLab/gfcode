;; sh-ensure-home!
;; Windows 上进入 gfsh 时补齐 HOME 环境变量（取 USERPROFILE）。
;;
;; 语法
;; ----
;; (sh-ensure-home!)
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; string? 或 #f
;; 处理后 HOME 的值。Windows 上 HOME 缺失/为空且 USERPROFILE 非空时
;; 写入 HOME=USERPROFILE；已有非空 HOME 不覆盖；POSIX 不改动环境。

(import (scheme base) (liii check) (liii os) (liii gfsh tool))

(check-set-mode! 'report-failed)

(define %old-home (getenv "HOME"))

(define %old-profile (getenv "USERPROFILE"))

(when (os-windows?)
  ;; HOME 缺失：从 USERPROFILE 补齐
  (unsetenv "HOME")
  (putenv "USERPROFILE" "C:\\gfsh-home-probe")
  (check (sh-ensure-home!) => "C:\\gfsh-home-probe")
  (check (getenv "HOME") => "C:\\gfsh-home-probe")
  ;; HOME 为空：同样补齐
  (putenv "HOME" "")
  (check (sh-ensure-home!) => "C:\\gfsh-home-probe")
  ;; 已有非空 HOME：不覆盖
  (putenv "HOME" "D:\\my-home")
  (check (sh-ensure-home!) => "D:\\my-home")
  ;; USERPROFILE 也缺失：保持现状不抛错
  (unsetenv "HOME")
  (unsetenv "USERPROFILE")
  (check (sh-ensure-home!) => #f)
) ;when

(when (not (os-windows?))
  ;; POSIX：不改动环境，HOME 缺失时保持 #f
  (unsetenv "HOME")
  (putenv "USERPROFILE" "/gfsh-should-not-leak")
  (check (sh-ensure-home!) => #f)
  (check (getenv "HOME") => #f)
) ;when

;; 还原环境
(if %old-home (putenv "HOME" %old-home) (unsetenv "HOME"))
(if %old-profile (putenv "USERPROFILE" %old-profile) (unsetenv "USERPROFILE"))

(check-report)
