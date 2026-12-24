;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; 项目结构探测：gfproject.json 定位与 domain 声明解析。
;; 供 discovery 判定项目根、区分 domain 内部库子树与扩展目录。

(define-library (liii pi code core extensions discovery project)
  (import (scheme base)
    (scheme process-context)
    (liii json)
    (liii list)
    (liii path)
    (liii string)
  ) ;import
  (export %find-project-root %project-domain-roots %domain-lib-root?
    %resolve-builtin-dirs %dedup-paths
  ) ;export
  (begin

    (define (%find-project-root dir)
      (let loop
        ((d (path-absolute (path dir))))
        (cond ((path-exists? (path-join d "gfproject.json")) d)
              ((path=? d (path-parent d)) #f)
              (else (loop (path-parent d)))
        ) ;cond
      ) ;let
    ) ;define

    (define (%read-domain-roots marker)
      (let ((marker (path-absolute marker)))
        (if (not (path-exists? marker))
          '()
          (catch #t
            (lambda () (%parse-domain-roots (string->json (path-read-text marker))))
            (lambda args '())
          ) ;catch
        ) ;if
      ) ;let
    ) ;define

    (define (%parse-domain-roots data)
      (let ((domains (and (json-object? data)
                       (json-contains-key? data "domains")
                       (json-ref data "domains")
                     ) ;and
            ) ;domains
           ) ;
        (if (json-object? domains)
          (map (lambda (name) (%domain-root-entry domains name)) (json-keys domains))
          '()
        ) ;if
      ) ;let
    ) ;define

    (define (%domain-root-entry domains name)
      (let ((entry (json-ref domains name)))
        (cons name
          (if (and (json-object? entry) (json-contains-key? entry "root"))
            (json-ref entry "root")
            name
          ) ;if
        ) ;cons
      ) ;let
    ) ;define

    (define (%project-domain-roots root)
      (let ((own (%read-domain-roots (path-join root "gfproject.json"))))
        (if (pair? own)
          own
          (%read-domain-roots (path-join (path-parent root) "gfproject.json"))
        ) ;if
      ) ;let
    ) ;define

    (define (%domain-lib-root? root domain-roots normalize)
      (let ((root-name (path-name root)))
        (and (string? root-name)
          (not (string-null? root-name))
          (or (%domain-self-subdir? root root-name)
            (%parent-domain-match? root domain-roots normalize)
          ) ;or
        ) ;and
      ) ;let
    ) ;define

    (define (%domain-self-subdir? root root-name)
      (let ((self-dir (path-join root "gfcode" root-name)))
        (and (path-exists? self-dir)
          (path-dir? self-dir)
          (not (path-exists? (path-join self-dir "index.scm")))
        ) ;and
      ) ;let
    ) ;define

    (define (%parent-domain-match? root domain-roots normalize)
      (let ((parent (path-parent (path-absolute root))))
        (find
          (lambda (d)
            (and (%domain-dir=? root parent d normalize)
              (%domain-self-subdir? root (car d))
            ) ;and
          ) ;lambda
          domain-roots
        ) ;find
      ) ;let
    ) ;define

    (define (%domain-dir=? root parent d normalize)
      (string=? (normalize root) (normalize (path-join parent (path (cdr d)))))
    ) ;define

    (define (%resolve-builtin-dirs builtin-dir source-candidates project-root)
      (cond
       ((get-environment-variable "PI_BUILTIN_EXTENSIONS_DIR")
        =>
        (lambda (dir) (list (%resolve-env-dir dir project-root)))
       ) ;
       (else
         (append (list builtin-dir)
           source-candidates
           (if project-root
             (list (path-join project-root ".gf" "gfcode"))
             (list (path ".gf/gfcode") (path "../.gf/gfcode"))
           ) ;if
         ) ;append
       ) ;else
      ) ;cond
    ) ;define

    (define (%resolve-env-dir dir project-root)
      (if (and project-root (path-relative? (path dir)))
        (path-join project-root dir)
        dir
      ) ;if
    ) ;define

    (define (%dedup-paths dirs normalize)
      (let loop
        ((rest dirs) (seen '()) (out '()))
        (if (null? rest)
          (reverse out)
          (let ((key (normalize (car rest))))
            (loop (cdr rest)
              (cons key seen)
              (if (member key seen) out (cons (car rest) out))
            ) ;loop
          ) ;let
        ) ;if
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
