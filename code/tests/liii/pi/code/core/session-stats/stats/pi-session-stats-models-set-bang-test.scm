;; pi-session-stats-models-set!
;; 更新 <pi-session-stats> 的 models 字段。
;;
;; 语法
;; ----
;; (pi-session-stats-models-set! stats models) -> unspecified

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
  (pi-session-stats-models-set! s '("glm-5.2-maas"))
  (check (pi-session-stats-models s) => '("glm-5.2-maas"))
) ;let

(check-report)
