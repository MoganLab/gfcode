(define-library (liii pi ai models remote kimi-coding)
  (export %kimi-decode %kimi-url)
  (import (scheme base) (liii json) (liii list) (liii string))
  (begin
    (define %kimi-url "https://api.kimi.com/coding/v1/models")
    (define (project obj)
      (let ((id (json-ref obj "id")))
        (unless (and (string? id) (not (string-null? id)))
          (error "Invalid catalog row")
        ) ;unless
        `(("id" . ,id)
          ("name" . ,(json-ref-string obj "display_name" id))
          ("contextWindow" . 1048576)
          ("maxTokens" . 131072)
          ("reasoning" . true)
          ("thinkingLevelMap"
           ("off" . null)
           ("low" . "low")
           ("high" . "high")
           ("max" . "max"))
          ("input" . #("text" "image")))
      ) ;let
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
