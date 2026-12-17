;; sh-home-dir
;; 平台 home 目录：Windows 取 USERPROFILE（原生环境无 HOME），其它取 HOME。
;;
;; 语法
;; ----
;; (sh-home-dir)
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; string? 或 #f
;; 非空的 home 目录字符串；平台 home 变量未设置或为空时返回 #f。

(import (scheme base) (liii check) (liii os) (liii gfsh state))

(check-set-mode! 'report-failed)

(define home-var (if (os-windows?) "USERPROFILE" "HOME"))

(define saved-home (getenv home-var))

(define fake-home (if (os-windows?) "C:\\gfsh-home-probe" "/home/gfsh-probe"))

(putenv home-var fake-home)
(check (sh-home-dir) => fake-home)

;; Windows 上即便没有 HOME 也能取到 home（USERPROFILE 兜底）
(when (os-windows?)
  (let ((saved-real-home (getenv "HOME")))
    (unsetenv "HOME")
    (check (sh-home-dir) => fake-home)
    (if saved-real-home (putenv "HOME" saved-real-home) (unsetenv "HOME"))
  ) ;let
) ;when

;; 未设置/为空：返回 #f
(putenv home-var "")
(check (sh-home-dir) => #f)
(unsetenv home-var)
(check (sh-home-dir) => #f)

;; 恢复原值：原未设置则 unsetenv，避免残留污染后续测试
(if saved-home (putenv home-var saved-home) (unsetenv home-var))

(check-report)
