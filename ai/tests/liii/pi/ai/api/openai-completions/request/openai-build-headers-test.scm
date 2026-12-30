;; openai-build-headers
;; 构造发往 OpenAI Chat Completions API 的 HTTP 请求头。
;;
;; 语法
;; ----
;; (openai-build-headers api-key [extra-headers config])
;;
;; 参数
;; ----
;; api-key : string? | #f
;; API 访问密钥。
;; extra-headers : list
;; 自定义请求头，支持 ${API_KEY} 模板与大小写不敏感覆盖默认头。
;; config : <pi-config> | alist | #f
;; 可选运行时配置，含 gfcode-version 时 User-Agent 为 gfcode/加版本号。
;;
;; 返回值
;; ----
;; alist
;; 包含 Content-Type、Authorization 与 User-Agent 的请求头列表；
;; 未注入有效版本号时 User-Agent 回退为 gfcode。

(import (liii check)
  (scheme char)
  (liii list)
  (liii json)
  (liii path)
  (liii sys)
  (liii pi ai config runtime)
  (liii pi ai api openai-completions request)
) ;import

(check-set-mode! 'report-failed)

(define %expected-version
  (let loop
    ((p (path-parent (path (library-file)))) (n 0))
    (if (> n 8)
      #f
      (let ((file (path-join p "gfproject.json")))
        (if (path-file? file)
          (json-ref-string (json-ref (string->json (path-read-text file)) "package")
            "version"
            #f
          ) ;json-ref-string
          (loop (path-parent p) (+ n 1))
        ) ;if
      ) ;let
    ) ;if
  ) ;let
) ;define

(define %expected-ua (string-append "gfcode/" %expected-version))

(check-true (string? %expected-version))

(let ((headers (openai-build-headers "sk-test-123")))
  (check (cdr (assoc "Content-Type" headers)) => "application/json")
  (check (cdr (assoc "Authorization" headers)) => "Bearer sk-test-123")
  (check (cdr (assoc "User-Agent" headers)) => "gfcode")
) ;let

(let ((headers (openai-build-headers "sk-test-123"
                 '()
                 (pi-cfg-set (make-pi-config) 'gfcode-version %expected-version)
               ) ;openai-build-headers
      ) ;headers
     ) ;
  (check (cdr (assoc "User-Agent" headers)) => %expected-ua)
  (check
    (length
      (filter (lambda (h) (string-ci=? (car h) "user-agent")) headers)
    ) ;length
    =>
    1
  ) ;check
) ;let

(let ((headers (openai-build-headers "sk-test-123"
                 '()
                 (list (cons 'gfcode-version %expected-version))
               ) ;openai-build-headers
      ) ;headers
     ) ;
  (check (cdr (assoc "User-Agent" headers)) => %expected-ua)
) ;let

(let ((headers (openai-build-headers "sk-test-123"
                 '(("user-agent" . "custom/9.9"))
                 (list (cons 'gfcode-version %expected-version))
               ) ;openai-build-headers
      ) ;headers
     ) ;
  (check (assoc "User-Agent" headers) => #f)
  (check (cdr (assoc "user-agent" headers)) => "custom/9.9")
) ;let

(let ((headers (openai-build-headers #f)))
  (check (cdr (assoc "Authorization" headers)) => "Bearer ")
) ;let

(let ((headers (openai-build-headers "sk-test" (list (cons "x-opencode-session" "sess-42")))
      ) ;headers
     ) ;
  (check (cdr (assoc "x-opencode-session" headers)) => "sess-42")
) ;let

(let ((headers (openai-build-headers "key-one"
                 '(("x-goog-api-key" . "${API_KEY}")
                   ("x-pair" . "${API_KEY}-suffix"))
               ) ;openai-build-headers
      ) ;headers
     ) ;
  (check (cdr (assoc "x-goog-api-key" headers)) => "key-one")
  (check (cdr (assoc "x-pair" headers)) => "key-one-suffix")
) ;let
(let ((headers (openai-build-headers "key-two" '(("x-goog-api-key"
                                                  . "${API_KEY}"))))
     ) ;
  (check (cdr (assoc "x-goog-api-key" headers)) => "key-two")
) ;let

(let ((headers (openai-build-headers "default-key"
                 '(("authorization" . "Custom token")
                   ("content-type" . "application/custom"))
               ) ;openai-build-headers
      ) ;headers
     ) ;
  (check (assoc "Authorization" headers) => #f)
  (check (assoc "Content-Type" headers) => #f)
  (check (cdr (assoc "authorization" headers)) => "Custom token")
  (check (cdr (assoc "content-type" headers)) => "application/custom")
) ;let

(check-catch 'type-error (openai-build-headers "key" '(("x-invalid" . 42))))

(check-report)
