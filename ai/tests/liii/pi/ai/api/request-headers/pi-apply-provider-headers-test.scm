;; pi-apply-provider-headers
;; 在协议组装完请求头后应用供应商的推理请求头规则。
;;
;; 语法
;; ----
;; (pi-apply-provider-headers provider model-id headers)
;;
;; 参数
;; ----
;; provider 为供应商标识，model-id 为生成请求体的原始模型 ID。
;; headers 是已包含认证、会话和自定义头的字符串键值对列表。
;;
;; 返回值
;; ----
;; gfcode-go-cn 返回只含一个编码后 model 头的列表，ID 非字符串或为空时抛 model-id-error。
;; 其他供应商原样返回 headers，不要求 model-id。
(import (liii check) (liii pi ai api request-headers))
(check-set-mode! 'report-failed)

(define kept
  '(("Authorization" . "Bearer fixture") ("session-id" . "session") ("X" . "x"))
) ;define

(define headers
  (append '(("Model" . "old") ("model" . "older")) kept '(("mOdEl" . "ignored")))
) ;define

(define (apply-id id)
  (pi-apply-provider-headers "gfcode-go-cn" id headers)
) ;define

(for-each
  (lambda (row)
    (check (apply-id (car row)) => (cons (cons "model" (cdr row)) kept))
  ) ;lambda
  '(("model-v2" . "model-v2")
    ("team/model-v2" . "team%2Fmodel-v2")
    ("gateway/v2/model:fast" . "gateway%2Fv2%2Fmodel%3Afast")
    ("team%2Fmodel-v2" . "team%252Fmodel-v2")
    ("中 A" . "%E4%B8%AD%20A")
    ("a-._~+" . "a-._~%2B"))
) ;for-each
(for-each (lambda (id) (check-catch 'model-id-error (apply-id id))) '(#f 3 ""))
(check (pi-apply-provider-headers "other" #f headers) => headers)
(check (pi-apply-provider-headers "other" "a/b" '()) => '())
(check (pi-apply-provider-headers "gfcode-go-cn" "a/b" '())
  =>
  '(("model" . "a%2Fb"))
) ;check
(check (pi-apply-provider-headers "gfcode-go-cn" "a/b" (apply-id "a/b"))
  =>
  (apply-id "a/b")
) ;check
(check (pi-apply-provider-headers "gfcode-go-cn" "next" (apply-id "a/b"))
  =>
  (apply-id "next")
) ;check

(check-report)
