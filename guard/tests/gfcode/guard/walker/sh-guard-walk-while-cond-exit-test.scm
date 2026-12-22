;; sh-guard-walk-while-cond-exit
;; while 条件即使体执行零次也会执行并留下副作用；退出状态须合并各轮 cond
;; 后快照而非仅初始与体后状态。回归：v=safe; while v=.. && false; do v=safe;
;; done; cd $v; touch escaped.txt 在 shell 中退出后 v=..，Guard 须 block。
;;
;; 语法
;; ----
;; (sh-guard-check-bash command cwd policy)
;; (sh-guard-walk ast (cwd "."))
;;
;; 参数
;; ----
;; command : string?
;; bash 命令文本。
;;
;; ast : pair?
;; bash->sh-stem 产生的 sh-stem。
;;
;; cwd : string?
;; 工作区目录，用于解析相对写目标与 cd 跟踪。
;;
;; policy : sh-guard-policy?
;; 当前策略快照。
;;
;; 返回值
;; ----
;; 策略裁决 sh-guard-decision?（条件副作用导致越界写时为 block）；以及
;; walker 调用列表。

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

(define ws (getcwd))

;; 复现回归：条件将 v 设为 ..（即使体零次执行），退出后 cd $v; touch escaped.txt
;; 落到工作区外，须 block。
(check (effect (sh-guard-check-bash "v=safe; while v=.. && false; do v=safe; done; cd $v; touch escaped.txt"
                 ws
                 default-policy
               ) ;sh-guard-check-bash
       ) ;effect
  =>
  'block
) ;check

;; 对照：无循环等价命令同样 block。
(check (effect (sh-guard-check-bash "v=..; cd $v; touch escaped.txt" ws default-policy)
       ) ;effect
  =>
  'block
) ;check

;; 条件无副作用且循环体不进入（条件写在工作区内），正常循环写不被误伤。
(check (effect (sh-guard-check-bash "while touch a.txt; do true; done" ws default-policy)
       ) ;effect
  =>
  'allow
) ;check

(check-report)
