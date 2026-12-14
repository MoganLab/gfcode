;; pi-openai-extra-headers
;; 合并两种 OpenAI 协议每次发送的额外请求头。
;;
;; 语法
;; ----
;; (pi-openai-extra-headers provider model-id config settings [url session-id])
;;
;; 参数
;; ----
;; provider、model-id 为运行时供应商和原始 ID。config、settings 可提供 headers。
;; Completions 另传 url、session-id 以保留 OpenCode 会话头。
;;
;; 返回值
;; ----
;; 返回额外头关联表。仅 gfcode-go-cn 替换全部 model 头，ID 非字符串或为空时抛 model-id-error。
(import (liii check) (liii pi ai api openai-extra-headers))
(check-set-mode! 'report-failed)

(define cfg '((headers ("Model" . "old") ("model" . "older") ("X" . "x"))))

(define settings '((headers ("mOdEl" . "unused") ("Y" . "y"))))

(define (headers id)
  (pi-openai-extra-headers "gfcode-go-cn" id cfg settings)
) ;define
(for-each
  (lambda (row)
    (check (headers (car row)) => `(("model" . ,(cdr row))
                                    ("X" . "x")
                                    ("Y" . "y")))
  ) ;lambda
  '(("model-v2" . "model-v2")
    ("team/model-v2" . "team%2Fmodel-v2")
    ("gateway/v2/model:fast" . "gateway%2Fv2%2Fmodel%3Afast")
    ("team%2Fmodel-v2" . "team%252Fmodel-v2")
    ("中 A" . "%E4%B8%AD%20A")
    ("a-._~+" . "a-._~%2B"))
) ;for-each
(for-each (lambda (id) (check-catch 'model-id-error (headers id))) '(#f 3 ""))
(check (pi-openai-extra-headers "other" #f cfg settings)
  =>
  (append (cdar cfg) (cdar settings))
) ;check
(check (pi-openai-extra-headers "other" "a/b" '() #f) => '())
(check (pi-openai-extra-headers "opencode"
         "a/b"
         '()
         '()
         "https://example.invalid"
         "session"
       ) ;pi-openai-extra-headers
  =>
  '(("x-opencode-session" . "session"))
) ;check

(check-report)
