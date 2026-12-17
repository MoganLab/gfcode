;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode app version)
  (import (scheme base) (liii json) (liii path) (liii sys) (liii gfproject tools))
  (export pi-version pi-version-from-root pi-code-root)
  (begin

    (define %self-source-file (library-file))

    (define %max-up-levels 8)

    (define (pi-code-root)
      (and %self-source-file
        (catch #t
          (lambda ()
            (let loop
              ((p (path-parent (path %self-source-file))) (n 0))
              (cond ((> n %max-up-levels) #f)
                    ((path-file? (path-join p "gfproject.json")) (path->string p))
                    (else (loop (path-parent p) (+ n 1)))
              ) ;cond
            ) ;let
          ) ;lambda
          (lambda args #f)
        ) ;catch
      ) ;and
    ) ;define

    (define (pi-version-from-root root)
      (and (string? root)
        (catch #t
          (lambda ()
            (let* ((file (path-join (path root) "gfproject.json"))
                   (pkg (json-ref (string->json (path-read-text file)) "package"))
                  ) ;
              (and (json-object? pkg) (json-ref-string pkg "version" #f))
            ) ;let*
          ) ;lambda
          (lambda args #f)
        ) ;catch
      ) ;and
    ) ;define

    (define (%tool-base-dir)
      (catch #t
        (lambda ()
          (let ((bundle (gfproject-resolve-tool-bundle "pi")))
            (and bundle (bundle-ref bundle "tool_base_dir"))
          ) ;let
        ) ;lambda
        (lambda args #f)
      ) ;catch
    ) ;define

    (define (pi-version)
      (or (pi-version-from-root (pi-code-root))
        (pi-version-from-root (%tool-base-dir))
        (version)
      ) ;or
    ) ;define

  ) ;begin
) ;define-library
