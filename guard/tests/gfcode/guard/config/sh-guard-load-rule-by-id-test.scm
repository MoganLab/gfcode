;; sh-guard-load-rule-by-id
;; 按 rule-id 到内置规则库 resources/rules/<id>.json 读取并校验一条规则。
;;
;; 语法
;; ----
;; (sh-guard-load-rule-by-id rule-id)
;;
;; 参数
;; ----
;; rule-id : string?
;; 内置规则库中的规则 ID。
;;
;; 返回值
;; ----
;; sh-guard-rule?
;; 校验通过的规则记录；rule-id 不存在、文件无法解析或字段非法时抛
;; sh-guard-config-error。

(set! *load-path*
  (append (list "." ".." "../.." "../../.." "../../../.." "../../../../..")
    *load-path*
  ) ;append
) ;set!

(import (scheme base) (liii check) (gfcode guard config) (gfcode guard types))
(check-set-mode! 'report-failed)

(let ((rule (sh-guard-load-rule-by-id "block.bash.rm")))
  (check-true (sh-guard-rule? rule))
  (check (sh-guard-rule-id rule) => "block.bash.rm")
  (check (sh-guard-rule-effect rule) => 'block)
  (check (sh-guard-rule-tool rule) => "bash")
  (check (sh-guard-rule-command rule) => "rm")
) ;let

;; 工作区内写保护规则：限定路径且不取反。
(let ((rule (sh-guard-load-rule-by-id "block.write.inside-workspace")))
  (check (sh-guard-rule-tool rule) => "write")
  (check (sh-guard-rule-path-prefix rule) => ".")
  (check (sh-guard-rule-path-prefix-negate rule) => #f)
) ;let

;; 引用不存在的 rule-id 视为配置错误（fail-closed）。
(check-catch 'sh-guard-config-error (sh-guard-load-rule-by-id "no.such.rule"))

(check-report)
