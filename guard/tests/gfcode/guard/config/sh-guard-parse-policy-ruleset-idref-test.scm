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

(import (scheme base)
  (liii check)
  (liii path)
  (liii string)
  (liii json)
  (gfcode guard config)
  (gfcode guard types)
) ;import
(check-set-mode! 'report-failed)

;; 内置默认 policy（ruleSets 形态 + rule-id 引用）应正确加载四条规则：
;; edit / write 的工作区外写保护（无 command），以及临时目录
;; 的 allow 放行（pathPrefix 为 @tmpdir token，优先级高于写保护）。
(let* ((default-path (sh-guard-default-policy-path))
       (policy
         (sh-guard-parse-policy (string->json (path-read-text (path default-path))))
       ) ;policy
       (rules (sh-guard-policy-rules policy))
      ) ;
  (check-false (sh-guard-policy-config-error policy))
  (check (length rules) => 6)
  (check (map sh-guard-rule-id rules)
    =>
    '("block.edit.outside-workspace" "block.write.outside-workspace"
      "block.bash.outside-workspace" "allow.edit.tmpdir" "allow.write.tmpdir"
      "allow.bash.tmpdir")
  ) ;check
  (check (sh-guard-rule-command (car rules)) => #f)
  (check (sh-guard-rule-tool (car rules)) => "edit")
  (check (sh-guard-rule-path-prefix (car rules)) => ".")
  (check (sh-guard-rule-path-prefix-negate (car rules)) => #t)
  (check (sh-guard-rule-command (cadr rules)) => #f)
  (check (sh-guard-rule-tool (cadr rules)) => "write")
  ;; bash 工作区外写保护规则：与 edit/write 同形，tool 为 bash。
  (check (sh-guard-rule-command (list-ref rules 2)) => #f)
  (check (sh-guard-rule-tool (list-ref rules 2)) => "bash")
  (check (sh-guard-rule-effect (list-ref rules 2)) => 'block)
  (check (sh-guard-rule-priority (list-ref rules 2)) => 20)
  (check (sh-guard-rule-path-prefix (list-ref rules 2)) => ".")
  (check (sh-guard-rule-path-prefix-negate (list-ref rules 2)) => #t)
  (check (sh-guard-rule-effect (list-ref rules 3)) => 'allow)
  (check (sh-guard-rule-tool (list-ref rules 3)) => "edit")
  (check (sh-guard-rule-path-prefix (list-ref rules 3)) => "@tmpdir")
  (check (sh-guard-rule-priority (list-ref rules 3)) => 30)
  (check (sh-guard-rule-effect (list-ref rules 4)) => 'allow)
  (check (sh-guard-rule-tool (list-ref rules 4)) => "write")
  (check (sh-guard-rule-path-prefix (list-ref rules 4)) => "@tmpdir")
  (check (sh-guard-rule-priority (list-ref rules 4)) => 30)
  ;; bash 临时目录放行规则：与 edit/write 同形，tool 为 bash。
  (check (sh-guard-rule-effect (list-ref rules 5)) => 'allow)
  (check (sh-guard-rule-tool (list-ref rules 5)) => "bash")
  (check (sh-guard-rule-path-prefix (list-ref rules 5)) => "@tmpdir")
  (check (sh-guard-rule-priority (list-ref rules 5)) => 30)
) ;let*

;; 引用不存在的 rule-id 视为配置错误（fail-closed）。
(let* ((json (string->json "{\"ruleSets\":{\"default\":{\"rules\":[\"no.such.rule\"]}},\"enabledRuleSets\":[\"default\"]}"
             ) ;string->json
       ) ;json
      ) ;
  (check-catch 'sh-guard-config-error (sh-guard-parse-policy json))
) ;let*

(check-report)
