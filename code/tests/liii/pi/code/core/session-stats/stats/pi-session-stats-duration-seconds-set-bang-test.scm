;; pi-session-stats-duration-seconds-set!
;; 更新 <pi-session-stats> 的 duration-seconds 字段。
;;
;; 语法
;; ----
;; (pi-session-stats-duration-seconds-set! stats seconds) -> unspecified

;;
;; 参数
;; ----
;; stats : pi-session-stats?
;; val : any
;;
;; 返回值
;; ------
;; unspecified

(import (scheme base) (liii check) (liii pi code core session-stats stats))

(check-set-mode! 'report-failed)

(let ((s (make-pi-session-stats "a.jsonl")))
  (pi-session-stats-duration-seconds-set! s 42)
  (check (pi-session-stats-duration-seconds s) => 42)
) ;let

(check-report)
