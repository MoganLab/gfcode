;; pi-fetch-remote-models
;; 获取并校验完整的供应商模型列表，不读写模型文件。
;;
;; 语法
;; ----
;; (pi-fetch-remote-models provider kind access capture refresh [site http])
;; 参数
;; ----
;; provider 为供应商名，kind 为 oauth 或 api-key；access 取得访问值，
;; capture 据此生成快照谓词，refresh 可在 OAuth 请求遭拒时续期一次。
;; site 为 Go 站点；http 可替换单次传输，接收 URL 和访问值，返回状态码与响应体的序对。
;; 返回值
;; ----
;; 返回模型向量和最后一次请求的快照谓词，失败抛 catalog-error。
(import (scheme base) (liii check) (liii pi ai models remote))
(check-set-mode! 'report-failed)

(define (fetch provider kind statuses body)
  (define token "old")
  (define requests 0)
  (define rotations 0)
  (define (send url key)
    (set! requests (+ requests 1))
    (let ((status (car statuses)))
      (set! statuses (cdr statuses))
      (cons status body)
    ) ;let
  ) ;define
  (define (rotate rejected)
    (set! rotations (+ rotations 1))
    (set! token "new")
    token
  ) ;define
  (define result
    (catch 'catalog-error
      (lambda ()
        (call-with-values
          (lambda ()
            (pi-fetch-remote-models provider
              kind
              (lambda () token)
              (lambda (key) (lambda () (equal? token key)))
              rotate
              "https://example.invalid"
              send
            ) ;pi-fetch-remote-models
          ) ;lambda
          (lambda (rows current?)
            (let ((valid (current?)))
              (set! token "changed")
              (list rows valid (current?))
            ) ;let
          ) ;lambda
        ) ;call-with-values
      ) ;lambda
      (lambda args 'failed)
    ) ;catch
  ) ;define
  (list result requests rotations)
) ;define

(define empty "{\"object\":\"list\",\"data\":[]}")
(check (fetch "kimi-coding" 'oauth '(401 200) empty) => '((#() #t #f) 2 1))
(check (fetch "kimi-coding" 'oauth '(401 401 200) empty) => '(failed 2 1))
(check (fetch "kimi-coding" 'api-key '(401 200) empty) => '(failed 1 0))
(check (fetch "deepseek" 'oauth '(200) empty) => '(failed 0 0))
(check (fetch "deepseek" 'api-key '(200) "bad") => '(failed 1 0))
(check (fetch "deepseek"
         'api-key
         '(200)
         (string-append empty (make-string 4194304 #\space))
       ) ;fetch
  =>
  '(failed 1 0)
) ;check
(check (fetch "kimi-coding"
         'api-key
         '(200)
         "{\"data\":[{\"id\":\"x\",\"limit\":{\"context\":42}},{\"id\":\"x\",\"limit\":{\"context\":42}}]}"
       ) ;fetch
  =>
  '(failed 1 0)
) ;check

(check-report)
