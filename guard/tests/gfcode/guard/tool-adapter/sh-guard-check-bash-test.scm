;; sh-guard-check-bash
;; 将 bash 文本解析为 AST 并返回 Guard 最终决策，所有安全错误均 block。
;;
;; 语法
;; ----
;; (sh-guard-check-bash command cwd policy)
;;
;; 参数
;; ----
;; command : string?
;; bash 工具输入的命令文本。
;;
;; cwd : string?
;; 项目工作目录；PR 2 仅传递该分析上下文。
;;
;; policy : sh-guard-policy?
;; 当前策略快照。
;;
;; 返回值
;; ----
;; sh-guard-decision?
;; 正常检查返回 allow/block；非法输入、解析失败、动态命令名和分析异常均返回 block。

(set! *load-path*
  (append (list "." ".." "../.." "../../.." "../../../.." "../../../../..")
    *load-path*
  ) ;append
) ;set!

(import (scheme base)
  (liii check)
  (liii gfsh parser)
  (gfcode guard tool-adapter)
  (gfcode guard types)
) ;import
(check-set-mode! 'report-failed)

(define policy (make-sh-guard-policy '() #f))
(check (sh-guard-decision-effect (sh-guard-check-bash "echo ok" "." policy))
  =>
  'allow
) ;check
(check (sh-guard-decision-effect (sh-guard-check-bash #f "." policy)) => 'block)
(check (sh-guard-decision-effect (sh-guard-check-bash "echo hi >" "." policy))
  =>
  'block
) ;check
(check (sh-guard-decision-effect (sh-guard-check-bash "$COMMAND status" "." policy))
  =>
  'block
) ;check

;; while 循环不再被 guard 整条拦截：解析成功产出 sh-while 节点，
;; guard 能分析其中的 echo 命令（空策略下 allow）。
;; 执行层不支持 while 是 sh-stem-eval 的职责，与 guard 无关。
(check (sh-guard-decision-effect (sh-guard-check-bash "while true; do echo 1; done" "." policy)
       ) ;sh-guard-decision-effect
  =>
  'allow
) ;check

(define broken (make-sh-guard-policy '() "broken policy"))
(check (sh-guard-decision-effect (sh-guard-check-bash "echo ok" "." broken))
  =>
  'block
) ;check

(check
 ((sh-guard-check-tool-call ".") '((tool . "read") (input (path . "README.md"))))
 =>
 'continue
) ;check

(check-report)
