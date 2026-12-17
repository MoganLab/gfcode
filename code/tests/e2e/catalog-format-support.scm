;; All three providers must reformat compact files even without semantic changes.
(import (scheme base) (liii string) (liii json) (liii path) (liii check))

(define* (check-catalog-format file sync! level (input #("text")))
  (define text (path-read-text file))
  (define model (string->json text))
  (define keys (json-keys model))
  (check (json-ref model "$schema")
    =>
    "https://case-lambda.org/agent/model.schema.json"
  ) ;check
  (check-true (string-contains? text "\n  \"id\": \""))
  (check-true (string-contains? text
                (string-append "\n  \"thinkingLevelMap\": {\n    \"" level "\": ")
              ) ;string-contains?
  ) ;check-true
  (check-true (string-contains? text "\n  \"input\": [\n    \"text\""))
  (check (json-ref model "input") => input)
  (let loop
    ((rest keys))
    (unless (null? rest)
      (check-false (member (car rest) (cdr rest)))
      (loop (cdr rest))
    ) ;unless
  ) ;let
  (path-write-text file (json->string model))
  (sync!)
  (check (path-read-text file) => text)
  (sync!)
  (check (path-read-text file) => text)
  (check (string->json (path-read-text file)) => model)
) ;define*
