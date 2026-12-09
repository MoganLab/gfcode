;; responses-map-usage
;; 将 Responses usage 对象映射为标准 usage alist。
;;
;; 语法
;; ----
;; (responses-map-usage usage-meta)
;;
;; 参数
;; ----
;; usage-meta : alist。input_tokens / output_tokens 顶层，details 取子字段。
;;
;; 返回值
;; ----
;; 标准 usage alist。

(import (liii check) (liii pi ai api openai-responses))

(check-set-mode! 'report-failed)

(let ((usage
        (responses-map-usage '(("input_tokens" . 12)
                               ("output_tokens" . 7)
                               ("input_tokens_details" ("cached_tokens" . 4))
                               ("output_tokens_details"
                                ("reasoning_tokens" . 3)))
        ) ;responses-map-usage
      ) ;usage
     ) ;
  (check (cdr (assoc 'input usage)) => 12)
  (check (cdr (assoc 'output usage)) => 7)
  (check (cdr (assoc 'cacheRead usage)) => 4)
  (check (cdr (assoc 'reasoning usage)) => 3)
  (check (cdr (assoc 'totalTokens usage)) => 19)
) ;let

(check-report)
