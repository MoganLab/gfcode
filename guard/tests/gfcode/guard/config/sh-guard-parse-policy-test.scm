;; sh-guard-parse-policy
;; 接收 JSON 对象并构造已校验的策略。
;;
;; 语法
;; ----
;; (sh-guard-parse-policy json)
;;
;; 参数
;; ----
;; 参数见语法；路径函数只接收其声明的 cwd 或无参数。
;;
;; 返回值
;; ----
;; any?
;; 返回策略快照或配置路径字符串。
;;
(set! *load-path*
  (append (list "." ".." "../.." "../../.." "../../../.." "../../../../..")
    *load-path*
  ) ;append
) ;set!

(import (scheme base)
  (liii check)
  (gfcode guard config)
  (gfcode guard types)
  (liii json)
) ;import
(check-set-mode! 'report-failed)

(check (sh-guard-policy? (sh-guard-parse-policy (string->json "{\"rules\":[]}")))
  =>
  #t
) ;check

;; command 缺省合法：tool 维度的写保护规则不需要命令名。
(check (sh-guard-policy? (sh-guard-parse-policy (string->json "{\"rules\":[{\"id\":\"block.edit.outside\",\"effect\":\"block\",\"tool\":\"edit\",\"pathPrefix\":\".\",\"pathPrefixNegate\":true,\"reason\":\"outside\"}]}"
                                                ) ;string->json
                         ) ;sh-guard-parse-policy
       ) ;sh-guard-policy?
  =>
  #t
) ;check

;; tool 缺省为 bash，pathPrefixNegate 缺省为 #f。
(let ((rule
        (car (sh-guard-policy-rules (sh-guard-parse-policy (string->json "{\"rules\":[{\"id\":\"plain\",\"effect\":\"block\",\"command\":\"rm\"}]}"
                                                           ) ;string->json
                                    ) ;sh-guard-parse-policy
             ) ;sh-guard-policy-rules
        ) ;car
      ) ;rule
     ) ;
  (check (sh-guard-rule-tool rule) => "bash")
  (check (sh-guard-rule-path-prefix rule) => #f)
  (check (sh-guard-rule-path-prefix-negate rule) => #f)
) ;let

;; pathPrefixNegate 必须与 pathPrefix 同时出现。
(check-catch 'sh-guard-config-error
  (sh-guard-parse-policy (string->json "{\"rules\":[{\"id\":\"bad\",\"effect\":\"block\",\"tool\":\"edit\",\"pathPrefixNegate\":true,\"reason\":\"r\"}]}"
                         ) ;string->json
  ) ;sh-guard-parse-policy
) ;check-catch

;; pathPrefixNegate 必须是布尔值。
(check-catch 'sh-guard-config-error
  (sh-guard-parse-policy (string->json "{\"rules\":[{\"id\":\"bad\",\"effect\":\"block\",\"tool\":\"edit\",\"pathPrefix\":\".\",\"pathPrefixNegate\":\"yes\",\"reason\":\"r\"}]}"
                         ) ;string->json
  ) ;sh-guard-parse-policy
) ;check-catch

(check-report)
