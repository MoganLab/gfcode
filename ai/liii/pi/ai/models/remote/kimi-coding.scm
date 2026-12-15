(define-library (liii pi ai models remote kimi-coding)
  (export %kimi-decode %kimi-url)
  (import (scheme base)
    (liii json)
    (liii list)
    (liii string)
    (liii pi ai thinking)
  ) ;import
  (begin
    (define %kimi-url "https://api.kimi.com/coding/v1/models")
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
    (define (%kimi-decode text)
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
  ) ;begin
) ;define-library
