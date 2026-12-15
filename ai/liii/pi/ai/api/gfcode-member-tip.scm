(define-library (liii pi ai api gfcode-member-tip)
  (export pi-gfcode-member-error-message %member-error %member-status?)
  (import (scheme base)
    (only (liii json) json-object? json-ref string->json)
    (only (liii string) string-trim string-null?)
    (only (liii string-cursor) string-filter)
    (only (liii tui text-width core) strip-ansi)
    (only (liii pi ai abort) pi-aborted?)
    (only (liii pi ai auth oauth gfcode-go-cn) %go-usable?)
    (only (liii pi ai auth oauth store) pi-oauth-store-ref)
    (only (liii pi ai config credential) pi-credential-access pi-credential-region)
    (only (liii pi ai config runtime) pi-cfg-ref)
    (only (liii pi ai message) pi-assistant-message)
    (only (liii pi ai models remote http) %catalog-get)
  ) ;import
  (begin
    (define provider "gfcode-go-cn")
    (define (%member-status? name status)
      (and (memv status '(401 403)) (equal? name provider))
    ) ;define
    (define fallback "该功能需开通会员后使用")
    (define (plain-char? c)
      (let ((n (char->integer c)))
        (or (= n 10) (and (>= n 32) (not (<= 127 n 159))))
      ) ;let
    ) ;define

    (define (plain-text value)
      (and (string? value)
        (let ((text (string-trim (string-filter plain-char? (strip-ansi value)))))
          (and (not (string-null? text)) text)
        ) ;let
      ) ;and
    ) ;define

    (define (parse-object body)
      (catch #t
        (lambda () (let ((obj (string->json body))) (and (json-object? obj) obj)))
        (lambda args #f)
      ) ;catch
    ) ;define

    ;; 只有明确业务码可以在文案接口不可用时使用默认提示。
    (define (classify body)
      (let* ((obj (parse-object body)) (err (and obj (json-ref obj "error"))))
        (cond ((equal? err "token invalid or quota exceeded") 'gateway)
              ((and (json-object? err) (member (json-ref err "type") '(4051
                                                                       "4051")))
               (or (plain-text (json-ref err "message")) 'member)
              ) ;
              (else #f)
        ) ;cond
      ) ;let*
    ) ;define

    (define (configured-text response)
      (and (pair? response)
        (equal? (car response) 200)
        (let ((obj (parse-object (cdr response))))
          (and obj
            (equal? (json-ref obj "code") 0)
            (not (memq (json-ref obj "success") '(#f false)))
            (json-object? (json-ref obj "data"))
            (plain-text (json-ref obj "data" "message"))
          ) ;and
        ) ;let
      ) ;and
    ) ;define

    ;; 从已核对的凭据取站点，避免再次读配置时切换到了另一个地址。
    (define (current-site cfg access)
      (let* ((dir (or (pi-cfg-ref cfg 'config-dir) (pi-cfg-ref cfg 'agent-dir)))
             (store (pi-cfg-ref cfg 'oauth-store))
             (cred (and store (pi-oauth-store-ref store provider)))
            ) ;
        (and dir
          cred
          (string? access)
          (not (string-null? access))
          (equal? access (pi-credential-access cred))
          (%go-usable? cred dir)
          (pi-credential-region cred)
        ) ;and
      ) ;let*
    ) ;define

    (define (tip-get url access)
      (%catalog-get url access 2 65536)
    ) ;define

    (define (fetch-text cfg access get)
      (catch #t
        (lambda ()
          (let ((site (current-site cfg access)))
            (and site
              (let* ((url (string-append site "/api/v1/oauth2/gfcode_member_tip"))
                     (response (get url access))
                    ) ;
                (and (equal? site (current-site cfg access)) (configured-text response))
              ) ;let*
            ) ;and
          ) ;let
        ) ;lambda
        (lambda args #f)
      ) ;catch
    ) ;define

    (define* (pi-gfcode-member-error-message cfg access status body (get tip-get))
      (and (%member-status? (pi-cfg-ref cfg 'provider) status)
        (let ((result (classify body)))
          (cond ((string? result) result)
                ((eq? result 'member) (or (fetch-text cfg access get) fallback))
                ((eq? result 'gateway) (fetch-text cfg access get))
                (else #f)
          ) ;cond
        ) ;let
      ) ;and
    ) ;define*

    ;; 补取期间的取消也优先于原始请求的刷新或换 key。
    (define (%member-error cfg access status body model api map-usage)
      (and (%member-status? (pi-cfg-ref cfg 'provider) status)
        (let* ((text (and (not (pi-aborted?))
                       (pi-gfcode-member-error-message cfg access status body)
                     ) ;and
               ) ;text
               (aborted? (pi-aborted?))
              ) ;
          (and (or aborted? text)
            (pi-assistant-message '()
              :stop-reason   (if aborted? "aborted" "error")
              :error-message (and (not aborted?) text)
              :usage         (map-usage '())
              :provider      provider
              :model         model
              :api           api
            ) ;pi-assistant-message
          ) ;and
        ) ;let*
      ) ;and
    ) ;define
  ) ;begin
) ;define-library
