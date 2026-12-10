;; sh-guard-parse-policy（ruleSets + rule-id 引用）
;; 验证 ruleSets 形态下，rules 数组的 rule-id 字符串引用会到内置规则库
;; resources/rules/<id>.json 读取并加载该 rule。
;;
;; 语法
;; ----
;; (sh-guard-parse-policy json)
;;
;; 参数
;; ----
;; json : json-object?
;; string->json 的结果，可为顶层 rules 数组或 ruleSets 形态。
;;
;; 返回值
;; ----
;; sh-guard-policy?
;; rule-id 引用加载成功时返回含对应规则的 policy；引用不存在或加载失败
;; 视为配置错误。

(set! *load-path*
  (append (list "." ".." "../.." "../../.." "../../../.." "../../../../..")
    *load-path*
  ) ;append
) ;set!

(import (scheme base)
  (liii check)
  (liii path)
  (liii string)
  (liii json)
  (gfcode guard config)
  (gfcode guard types)
) ;import
(check-set-mode! 'report-failed)

;; 内置默认 policy（ruleSets 形态 + rule-id 引用）应正确加载五条规则：
;; bash 的 rm 拦截、edit / write 的工作区外写保护（无 command），以及临时目录
;; 的 allow 放行（pathPrefix 为 @tmpdir token，优先级高于写保护）。
(let* ((default-path (sh-guard-default-policy-path))
       (policy
         (sh-guard-parse-policy (string->json (path-read-text (path default-path))))
       ) ;policy
       (rules (sh-guard-policy-rules policy))
      ) ;
  (check-false (sh-guard-policy-config-error policy))
  (check (length rules) => 5)
  (check (map sh-guard-rule-id rules)
    =>
    '("block.bash.rm" "block.edit.outside-workspace"
      "block.write.outside-workspace" "allow.edit.tmpdir" "allow.write.tmpdir")
  ) ;check
  (check (sh-guard-rule-command (car rules)) => "rm")
  (check (sh-guard-rule-command (cadr rules)) => #f)
  (check (sh-guard-rule-tool (cadr rules)) => "edit")
  (check (sh-guard-rule-path-prefix (cadr rules)) => ".")
  (check (sh-guard-rule-path-prefix-negate (cadr rules)) => #t)
  (check (sh-guard-rule-command (caddr rules)) => #f)
  (check (sh-guard-rule-tool (caddr rules)) => "write")
  (check (sh-guard-rule-effect (list-ref rules 3)) => 'allow)
  (check (sh-guard-rule-tool (list-ref rules 3)) => "edit")
  (check (sh-guard-rule-path-prefix (list-ref rules 3)) => "@tmpdir")
  (check (sh-guard-rule-priority (list-ref rules 3)) => 30)
  (check (sh-guard-rule-effect (list-ref rules 4)) => 'allow)
  (check (sh-guard-rule-tool (list-ref rules 4)) => "write")
  (check (sh-guard-rule-path-prefix (list-ref rules 4)) => "@tmpdir")
  (check (sh-guard-rule-priority (list-ref rules 4)) => 30)
) ;let*

;; 引用不存在的 rule-id 视为配置错误（fail-closed）。
(let* ((json (string->json "{\"ruleSets\":{\"default\":{\"rules\":[\"no.such.rule\"]}},\"enabledRuleSets\":[\"default\"]}"
             ) ;string->json
       ) ;json
      ) ;
  (check-catch 'sh-guard-config-error (sh-guard-parse-policy json))
) ;let*

(check-report)
