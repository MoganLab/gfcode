;; orca-prefill-text
;; 读取 Orca 预填文本环境变量 ORCA_PI_PREFILL。仅返回非空字符串，否则 #f。
;;
;; 语法
;; ----
;; (orca-prefill-text)
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; (or #f string?)
;; ORCA_PI_PREFILL 非空时返回其值，否则 #f。

(import (scheme base)
  (scheme process-context)
  (liii check)
  (liii string)
  (liii os)
  (gfcode orca-prefill)
) ;import

(check-set-mode! 'report-failed)

;; 1. 读取 ORCA_PI_PREFILL
(let ((saved (get-environment-variable "ORCA_PI_PREFILL")))
  (putenv "ORCA_PI_PREFILL" "hello world")
  (check (orca-prefill-text) => "hello world")
  (if saved (putenv "ORCA_PI_PREFILL" saved) (unsetenv "ORCA_PI_PREFILL"))
) ;let

;; 2. 无 ORCA_PI_PREFILL 时返回 #f
(let ((saved (get-environment-variable "ORCA_PI_PREFILL")))
  (unsetenv "ORCA_PI_PREFILL")
  (check (orca-prefill-text) => #f)
  (if saved (putenv "ORCA_PI_PREFILL" saved) (unsetenv "ORCA_PI_PREFILL"))
) ;let

;; 3. 空白值视为缺失（返回 #f）
(let ((saved (get-environment-variable "ORCA_PI_PREFILL")))
  (putenv "ORCA_PI_PREFILL" "   ")
  (check (orca-prefill-text) => #f)
  (if saved (putenv "ORCA_PI_PREFILL" saved) (unsetenv "ORCA_PI_PREFILL"))
) ;let

(check-report)
