;; pi-session-stats-duration-seconds
;; 返回会话时长（秒）：头部 timestamp 到最后一条消息 timestamp 的间隔。
;;
;; 语法
;; ----
;; (pi-session-stats-duration-seconds stats)
;;
;; 参数
;; ----
;; stats : pi-session-stats
;; 会话统计 record。
;;
;; 返回值
;; ----
;; number 或 #f
;; 时长秒数；无消息或时间戳解析失败时为 #f。
;;

(import (scheme base)
  (liii check)
  (liii pi code core session-stats token-stats)
  (liii pi code core session-stats stats)
) ;import

(check-set-mode! 'report-failed)

(let ((s (make-pi-session-stats #f
           #f
           #f
           0
           0
           0
           0
           0
           (make-pi-session-token-stats 0 0 0 0)
           0
           '()
           187
         ) ;make-pi-session-stats
      ) ;s
     ) ;
  (check (pi-session-stats-duration-seconds s) => 187)
) ;let

(let ((s (make-pi-session-stats #f)))
  (check (pi-session-stats-duration-seconds s) => #f)
) ;let

(check-report)
