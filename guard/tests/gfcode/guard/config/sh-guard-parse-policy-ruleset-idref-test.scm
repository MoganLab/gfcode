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

;; 内置默认 policy（ruleSets 形态 + rule-id 引用）应正确加载 block.bash.rm。
(let* ((default-path (sh-guard-default-policy-path))
       (policy (sh-guard-parse-policy
                 (string->json (path-read-text (path default-path)))))
      ) ;
  (check-false (sh-guard-policy-config-error policy))
  (check (length (sh-guard-policy-rules policy)) => 1)
  (check (sh-guard-rule-id (car (sh-guard-policy-rules policy)))
    => "block.bash.rm")
  (check (sh-guard-rule-command (car (sh-guard-policy-rules policy)))
    => "rm")
) ;let*

;; 引用不存在的 rule-id 视为配置错误（fail-closed）。
(let* ((json (string->json
               "{\"ruleSets\":{\"default\":{\"rules\":[\"no.such.rule\"]}},\"enabledRuleSets\":[\"default\"]}"))
      ) ;
  (check-catch 'sh-guard-config-error (sh-guard-parse-policy json))
) ;let*

(check-report)
