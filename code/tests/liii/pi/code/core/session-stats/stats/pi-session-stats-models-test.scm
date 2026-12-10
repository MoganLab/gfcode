;; pi-session-stats-models
;; 返回会话内 assistant 消息出现过的模型 id 去重列表（首次出现序）。
;;
;; 语法
;; ----
;; (pi-session-stats-models stats)
;;
;; 参数
;; ----
;; stats : pi-session-stats
;; 会话统计 record。
;;
;; 返回值
;; ----
;; list
;; 模型 id 字符串列表，无模型时为空列表。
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
           '("glm-5.2-maas" "k3.1-pro")
         ) ;make-pi-session-stats
      ) ;s
     ) ;
  (check (pi-session-stats-models s) => '("glm-5.2-maas" "k3.1-pro"))
) ;let

(let ((s (make-pi-session-stats #f)))
  (check (pi-session-stats-models s) => '())
) ;let

(check-report)
