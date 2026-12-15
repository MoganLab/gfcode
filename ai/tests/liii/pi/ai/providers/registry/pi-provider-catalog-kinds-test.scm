;; pi-provider-catalog-kinds
;; 查询目录请求允许的凭据类型，并验证登记与远端解码器一致。
;;
;; 语法
;; ----
;; (pi-provider-catalog-kinds provider)
;; 参数
;; ----
;; provider 为字符串或符号。
;; 返回值
;; ----
;; 返回允许的目录凭据类型列表，未知供应商返回空表。
(import (scheme base)
  (liii check)
  (liii pi ai providers registry)
  (liii pi ai models remote)
) ;import
(check-set-mode! 'report-failed)

(define expected
  '(("gfcode-go-cn" oauth)
    ("kimi-coding" oauth api-key)
    ("deepseek" api-key)
    ("qwen-token-plan-cn" api-key)
    ("minimax-cn" api-key))
) ;define
(for-each
  (lambda (provider)
    (let* ((row (assoc provider expected)) (kinds (if row (cdr row) '())))
      (check (pi-provider-catalog-kinds provider) => kinds)
      (check (pi-provider-catalog? provider) => (pair? kinds))
      (for-each
        (lambda (kind)
          (call-with-values
            (lambda ()
              (pi-fetch-remote-models provider
                kind
                (lambda () "fixture")
                (lambda (key) (lambda () #t))
                #f
                "https://example.invalid"
                (lambda args
                  (cons 200
                    (if (equal? provider "minimax-cn")
                      "{\"data\":[],\"has_more\":false}"
                      "{\"object\":\"list\",\"data\":[]}"
                    ) ;if
                  ) ;cons
                ) ;lambda
              ) ;pi-fetch-remote-models
            ) ;lambda
            (lambda (rows valid?) (check rows => #()) (check-true (valid?)))
          ) ;call-with-values
        ) ;lambda
        kinds
      ) ;for-each
    ) ;let*
  ) ;lambda
  (cons "unknown" PI_SUPPORTED_PROVIDERS)
) ;for-each
(check (pi-provider-catalog-kinds 'deepseek) => '(api-key))

(check-report)
