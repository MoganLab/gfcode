;; pi-gfcode-member-error-message
;; 仅为 gfcode-go-cn 已识别的会员拒绝响应选择提示。
;;
;; 语法
;; ----
;; (pi-gfcode-member-error-message config access status body [get])
;;
;; 参数
;; ----
;; config : pi-config 或 alist，包含 provider、配置目录及 oauth-store。
;; access : string，本次推理使用的凭据。
;; status : integer，推理 HTTP 状态码。
;; body : string，推理响应原文。
;; get : procedure，可选，接收 URL 和 access，返回 (status . body)。
;;
;; 返回值
;; ----
;; 返回清理后的文案字符串或 #f。明确的 4051 补取失败时返回短文案；
;; 网关样例补取失败或未命中时返回 #f，交给原有错误处理。
(import (scheme base)
  (liii check)
  (liii path)
  (liii tempfile)
  (liii pi ai config credential)
  (liii pi ai auth oauth store)
  (liii pi ai api gfcode-member-tip)
) ;import
(check-set-mode! 'report-failed)

(define provider "gfcode-go-cn")

(define site "https://liiistem.cn")

(define (credential access)
  (pi-credential provider #f "oauth" access "fixture" 9999999999999 site)
) ;define

(define missing "{\"error\":{\"type\":4051}}")

(define gateway "{\"error\":\"token invalid or quota exceeded\"}")

(define fallback "该功能需开通会员后使用")

(define success
  (cons 200
    "{\"code\":0,\"message\":\"成功\",\"data\":{\"message\":\"\\u001b[31m开通\\u001b[0m\\nhttps://example.org\\u0007\"}}"
  ) ;cons
) ;define

(define tip "开通\nhttps://example.org")

(define (verify dir)
  (define store (pi-make-oauth-store (list (credential "current"))))
  (define cfg `((provider . ,provider)
                (agent-dir . ,dir)
                (oauth-store . ,store)))
  (define (expect status body response expected count)
    (let ((calls 0))
      (define (get url key)
        (set! calls (+ calls 1))
        (check url => "https://liiistem.cn/api/v1/oauth2/gfcode_member_tip")
        (check key => "current")
        (if (procedure? response) (response) response)
      ) ;define
      (check (pi-gfcode-member-error-message cfg "current" status body get)
        =>
        expected
      ) ;check
      (check calls => count)
    ) ;let
  ) ;define
  (expect 401
    "{\"error\":{\"type\":\"4051\",\"message\":\"\\u001b]0;title\\u0007开通\\nhttps://example.org\"}}"
    #f tip 0
  ) ;expect
  (expect 403 "{\"error\":{\"type\":4051,\"message\":\"提示\"}}" #f "提示" 0)
  (for-each (lambda (body) (expect 403 body success tip 1))
    (list gateway missing "{\"error\":{\"type\":4051,\"message\":12}}"
      "{\"error\":{\"type\":\"4051\",\"message\":\" \\t\\u001b[0m\"}}"
    ) ;list
  ) ;for-each
  (for-each (lambda (status)
              (expect status missing success #f 0)
              (expect status gateway success #f 0)
            ) ;lambda
    '(200 400 404 429 500)
  ) ;for-each
  (for-each (lambda (body) (expect 403 body success #f 0))
    '("" "{" "null" "[]" "{\"error\":{\"type\":4050}}"
      "{\"error\":\"token expired\"}"
      "{\"error\":\"token invalid or quota exceeded!\"}"
      "{\"error\":{\"message\":\"token invalid or quota exceeded\"}}")
  ) ;for-each
  (for-each (lambda (result)
              (expect 401 gateway result #f 1)
              (expect 403 missing result fallback 1)
            ) ;lambda
    (list (lambda () (error "timeout"))
      #f
      (cons 401 (cdr success))
      (cons 403 (cdr success))
      (cons 404 (cdr success))
      (cons 201 (cdr success))
      (cons 200 "bad")
      (cons 200 "{\"code\":0,\"message\":\"成功\"}")
      (cons 200 "{\"data\":{\"message\":\"bad\"}}")
      (cons 200 "{\"code\":1,\"data\":{\"message\":\"bad\"}}")
      (cons 200 "{\"code\":0,\"success\":false,\"data\":{\"message\":\"bad\"}}")
      (cons 200 "{\"code\":0,\"data\":{\"message\":42}}")
      (cons 200 "{\"code\":0,\"data\":{\"message\":\" \\n\"}}")
    ) ;list
  ) ;for-each
  (expect 403
    gateway
    (lambda () (pi-oauth-store-set! store (credential "next")) success)
    #f
    1
  ) ;expect
  (expect 403 gateway success #f 0)
  (pi-oauth-store-set! store (credential "current"))
  (set! cfg (cons '(provider . "other") cfg))
  (expect 403 missing success #f 0)
  (expect 401 gateway success #f 0)
  (set! cfg (cdr cfg))
  (path-mkdir (path-join dir "models"))
  (expect 403
    gateway
    (lambda ()
      (path-write-text (path-join dir "models/gfcode-go-cn.json")
        "{\"baseUrl\":\"https://example.org\"}"
      ) ;path-write-text
      success
    ) ;lambda
    #f
    1
  ) ;expect
  (expect 403 gateway success #f 0)
) ;define
(with-temp-dir verify)

(check-report)
