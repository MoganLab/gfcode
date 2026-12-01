;; responses-build-request-body
;; 返回请求体；仅正整数限额对应 max_output_tokens 字段。
;;
;; 语法
;; ----
;; (responses-build-request-body model-id input stream? tools max-tokens)
;;
;; 参数
;; ----
;; 输入模型名、消息向量、流式标志、工具列表与输出限额。
;;
;; 返回值
;; ----
;; 返回请求体；仅正整数限额对应 max_output_tokens 字段。

(import (scheme base) (liii check) (liii pi ai api openai-responses msg))

(check-set-mode! 'report-failed)

(let ((body (responses-build-request-body "m" #() #f '() 0)))
  (check (assoc "max_output_tokens" body) => #f)
  (check (cdr (assoc "input" body)) => #())
) ;let
(check (cdr (assoc "max_output_tokens" (responses-build-request-body "m" #() #t '() 1))
       ) ;cdr
  =>
  1
) ;check

(check-report)
