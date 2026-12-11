(define-library (liii pi code config models-http-list kimi-coding)
  (export %kimi-sync! %kimi-ready? %kimi-http)
  (import (scheme base)
    (liii json)
    (liii list)
    (liii string)
    (liii pi ai thinking)
    (liii pi ai auth oauth store)
    (liii pi code config oauth kimi-coding)
    (liii pi code config models-http-list models-public sync)
    (liii pi code config models-http-list models-public writer)
  ) ;import
  (begin
    (define %kimi-http (make-parameter #f))
    (define (literal entry key)
      (let ((v (json-ref entry key)))
        (and (string? v)
          (not (string-null? (string-trim-both v)))
          (not (string-contains? v "$"))
          (not (string-starts? v "!"))
          v
        ) ;and
      ) ;let
    ) ;define
    (define (%kimi-ready? dir kind)
      (let ((entry (%kimi-disk dir)))
        (and entry
          (case kind
           ((oauth)
            (and (equal? (json-ref entry "type") "oauth")
              (literal entry "access")
              (literal entry "refresh")
              #t
            ) ;and
           ) ;
           ((api-key)
            (and (equal? (json-ref entry "type") "api_key") (literal entry "key") #t)
           ) ;
           (else #f)
          ) ;case
        ) ;and
      ) ;let
    ) ;define
    (define (as-list x)
      (if (vector? x) (vector->list x) '())
    ) ;define
    (define (project obj)
      (let* ((id (json-ref obj "id"))
             (n (json-ref obj "limit" "context"))
             (type (json-ref obj "reasoning" "type"))
             (input (as-list (json-ref obj "modalities" "input")))
             (effort (as-list (json-ref obj "reasoning" "effort" "valid")))
             (levels
               (filter
                 (lambda (s) (and (not (equal? s "off")) (member s effort)))
                 pi-thinking-levels
               ) ;filter
             ) ;levels
             (on? (member type '("only" "both")))
             (mapping
               (append (if (equal? type "only") '() '(("off" . "off")))
                 (if on? (map (lambda (s) (cons s s)) levels) '())
               ) ;append
             ) ;mapping
            ) ;
        (unless (and (string? id) (not (string-null? id)) (integer? n) (> n 0))
          (error "Invalid catalog row")
        ) ;unless
        `(("id" . ,id)
          ("name" . ,(json-ref-string obj "display_name" id))
          ("contextWindow" . ,n)
          ("reasoning" . ,(if on? 'true 'false))
          ("thinkingLevelMap" . ,(if (null? mapping) '(("off" . null)) mapping))
          ("input"
           . ,(list->vector (filter (lambda (s) (member s input))
                              '("text" "image")))))
      ) ;let*
    ) ;define
    (define (decode text)
      (let* ((obj (string->json text)) (rows (json-ref obj "data")))
        (unless
          (and (vector? rows)
            (every (lambda (key) (member (json-ref obj key) '(() null false #f
                                                              "")))
              '("has_more" "truncated" "next_cursor" "next_page" "next")
            ) ;every
          ) ;and
          (error "Incomplete catalog")
        ) ;unless
        (list->vector (map project (vector->list rows)))
      ) ;let*
    ) ;define
    (define (%kimi-sync! dir cfg kind expected)
      (define stamp expected)
      (define store (pi-make-oauth-store '()))
      (define (current?)
        (and stamp (equal? stamp (%kimi-stamp (%kimi-disk dir))))
      ) ;define
      (define (renew rejected)
        (and (current?)
          (let ((key (%kimi-refresh store dir '() rejected #f stamp)))
            (let ((entry (%kimi-disk dir)))
              (and key
                (equal? key (json-ref entry "access"))
                (begin
                  (set! stamp (%kimi-stamp entry))
                  key
                ) ;begin
              ) ;and
            ) ;let
          ) ;let
        ) ;and
      ) ;define
      (define ctx
        (if (eq? kind 'oauth)
          (%context 'oauth
            (lambda () (renew #f))
            (lambda (key)
              (lambda () (and (current?) (equal? key (json-ref (%kimi-disk dir) "access"))))
            ) ;lambda
            renew
          ) ;%context
          (%provider-key-context dir "kimi-coding" #f current?)
        ) ;if
      ) ;define
      (unless (and (current?) (%kimi-ready? dir kind))
        (error 'catalog-error "Saved login changed")
      ) ;unless
      (%sync! dir
        ctx
        '(oauth api-key)
        "https://api.kimi.com/coding/v1/models"
        decode
        (lambda (rows valid?)
          (%write-models! dir
            "kimi-coding"
            %display-name
            (lambda args #t)
            valid?
            rows
            :complete? 'strict
          ) ;%write-models!
        ) ;lambda
        (%kimi-http)
      ) ;%sync!
    ) ;define
  ) ;begin
) ;define-library
