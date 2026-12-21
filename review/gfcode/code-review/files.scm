;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode code-review files)
  (import (scheme base)
    (liii string)
    (liii list)
    (liii path)
    (liii pi code core tools read)
    (liii pi code core tools truncate)
    (liii pi code utils git)
    (gfcode code-review language)
  ) ;import
  (export PI_REVIEW_MAX_FILES PI_REVIEW_MAX_FILE_CHARS pi-parse-changed-files
    pi-changed-files-command pi-collect-changed-files pi-review-file-records
  ) ;export
  (begin

    (define PI_REVIEW_MAX_FILES 10)
    (define PI_REVIEW_MAX_FILE_CHARS 4000)

    (define (%truncate-content content)
      (let-values (((truncated truncated?) (pi-truncate-line content PI_REVIEW_MAX_FILE_CHARS)))
        (if truncated? (string-append truncated "\n[truncated]") truncated)
      ) ;let-values
    ) ;define

    (define (%read-file-content file-path)
      (catch #t
        (lambda ()
          (if (path-exists? (path file-path)) (path-read-text (path file-path)) "")
        ) ;lambda
        (lambda _ "")
      ) ;catch
    ) ;define

    (define (pi-review-file-records paths)
      (map
        (lambda (file-path)
          (list (cons 'path file-path)
            (cons 'language (pi-detect-language file-path))
            (cons 'content (%truncate-content (%read-file-content file-path)))
          ) ;list
        ) ;lambda
        paths
      ) ;map
    ) ;define

  ) ;begin
) ;define-library
