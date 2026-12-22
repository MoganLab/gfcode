;; sh-guard-walk-loop-control
;; break/continue 尚未支持：抛出 sh-guard-analysis-error，使策略层 fail-closed
;; 返回 block，避免 break 被当作普通命令继续分析而丢失真实循环退出状态。
;;
;; 语法
;; ----
;; (sh-guard-walk ast (cwd "."))
;; (sh-guard-check-bash command cwd policy)
;;
;; 参数
;; ----
;; ast : pair?
;; bash->sh-stem 产生的 sh-stem。
;;
;; cwd : string?
;; 可选工作目录，用于解析相对写目标与 cd 跟踪。
;;
;; policy : sh-guard-policy?
;; 当前策略快照。
;;
;; 返回值
;; ----
;; sh-guard-walk 遇到 break/continue 抛 sh-guard-analysis-error；策略层为 block。

(import (scheme base)
  (liii check)
  (liii os)
  (liii path)
  (liii json)
  (liii gfsh parser)
  (gfcode guard config)
  (gfcode guard walker)
  (gfcode guard tool-adapter)
  (gfcode guard workspace)
  (gfcode guard types)
) ;import
(check-set-mode! 'report-failed)

(define default-policy
  (sh-guard-parse-policy
    (string->json (path-read-text (path (sh-guard-default-policy-path))))
  ) ;sh-guard-parse-policy
) ;define

(define (effect decision)
  (sh-guard-decision-effect decision)
) ;define

;; break 抛 sh-guard-analysis-error。
(check-catch 'sh-guard-analysis-error
  (sh-guard-walk (bash->sh-stem "while true; do cd ..; break; cd gfcode2; done; touch a.txt")
    (getcwd)
  ) ;sh-guard-walk
) ;check-catch

;; continue 抛 sh-guard-analysis-error。
(check-catch 'sh-guard-analysis-error
  (sh-guard-walk (bash->sh-stem "while true; do continue; done") (getcwd))
) ;check-catch

;; 策略层 fail-closed：含 break/continue 的命令整体 block。
(check (effect (sh-guard-check-bash "while true; do cd ..; break; cd gfcode2; done; touch escaped.txt"
                 (getcwd)
                 default-policy
               ) ;sh-guard-check-bash
       ) ;effect
  =>
  'block
) ;check
(check (effect (sh-guard-check-bash "while true; do continue; done" (getcwd) default-policy)
       ) ;effect
  =>
  'block
) ;check

(check-report)
