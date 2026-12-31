;; responses-build-headers
;; 返回请求头列表，自定义头中的 ${API_KEY} 替换为当前值。
;;
;; 语法
;; ----
;; (responses-build-headers api-key [extra-headers session-id provider url config])
;;
;; 参数
;; ----
;; api-key : string? | #f
;; API 访问密钥。
;; extra-headers : list
;; 自定义请求头，支持 ${API_KEY} 模板与大小写不敏感覆盖。
;; session-id : string? | #f
;; 会话 ID，非空时按供应商生成会话头。
;; provider : string? | #f
;; 供应商标识，openrouter 使用 x-session-id。
;; url : string
;; 请求 URL，含 openrouter.ai 时按 OpenRouter 处理。
;; config : <pi-config> | alist | #f
;; 可选运行时配置，含 gfcode-version 时 User-Agent 为 gfcode/加版本号，否则回退为 gfcode。
;;
;; 返回值
;; ----
;; list
;; 包含 Content-Type、Authorization 与 User-Agent 的请求头列表。

(import (scheme base)
  (scheme char)
  (liii check)
  (liii json)
  (liii path)
  (liii sys)
  (liii list)
  (liii string)
  (liii pi ai api openai-responses request)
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

(check-true (string? %expected-version))

(let ((headers (responses-build-headers "sk-test")))
  (check (cdr (assoc "Content-Type" headers)) => "application/json")
  (check (cdr (assoc "Authorization" headers)) => "Bearer sk-test")
  (check (cdr (assoc "User-Agent" headers)) => "gfcode")
) ;let

(let ((headers (responses-build-headers "sk-test"
                 '()
                 #f
                 #f
                 ""
                 (list (cons 'gfcode-version %expected-version))
               ) ;responses-build-headers
      ) ;headers
     ) ;
  (check (cdr (assoc "User-Agent" headers))
    =>
    (string-append "gfcode/" %expected-version)
  ) ;check
  (check
    (length
      (filter (lambda (h) (string-ci=? (car h) "user-agent")) headers)
    ) ;length
    =>
    1
  ) ;check
) ;let

(let ((headers (responses-build-headers "sk-test"
                 '(("USER-AGENT" . "custom-ua"))
                 #f
                 #f
                 ""
                 (list (cons 'gfcode-version %expected-version))
               ) ;responses-build-headers
      ) ;headers
     ) ;
  (check (assoc "User-Agent" headers) => #f)
  (check (cdr (assoc "USER-AGENT" headers)) => "custom-ua")
) ;let

(for-each
  (lambda (bad)
    (let ((headers (responses-build-headers "sk-test"
                     '()
                     #f
                     #f
                     ""
                     (list (cons 'gfcode-version bad))
                   ) ;responses-build-headers
          ) ;headers
         ) ;
      (check (cdr (assoc "User-Agent" headers)) => "gfcode")
    ) ;let
  ) ;lambda
  '("" #f 42)
) ;for-each

(let ((headers (responses-build-headers "fixture" '(("authorization"
                                                     . "Custom ${API_KEY}")))
      ) ;headers
     ) ;
  (check (assoc "Authorization" headers) => #f)
  (check (cdr (assoc "authorization" headers)) => "Custom fixture")
) ;let

(let ((h (responses-build-headers #f
           '(("SESSION-ID" . "custom"))
           "sid"
           "local"
           "https://example.org"
         ) ;responses-build-headers
      ) ;h
     ) ;
  (check (assoc "session-id" h) => #f)
  (check (cdr (assoc "SESSION-ID" h)) => "custom")
  (check (cdr (assoc "x-client-request-id" h)) => "sid")
) ;let
(let ((h (responses-build-headers #f '() "sid" "openrouter" "https://example.org")))
  (check (cdr (assoc "x-session-id" h)) => "sid")
  (check (assoc "x-client-request-id" h) => #f)
) ;let

(check-catch 'type-error (responses-build-headers 42))

(check-report)
