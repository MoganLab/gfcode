;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi code core extensions discovery)
  (import (scheme base)
    (scheme process-context)
    (liii string)
    (liii list)
    (liii path)
    (liii os)
    (liii sort)
    (liii pi code core tools read)
    (liii pi code core extensions discovery project)
  ) ;import
  (export pi-scan-extension-dir pi-discover-extensions
    pi-default-builtin-extensions-dir pi-disable-guard! pi-guard-disabled?
  ) ;export
  (begin

    (define *guard-disabled* #f)

    (define (%guard-cli-arg?)
      (let ((argv (command-line)))
        (and (list? argv) (and (member "--no-guard" argv) #t))
      ) ;let
    ) ;define

    (define (pi-disable-guard!)
      (set! *guard-disabled* #t)
    ) ;define

    (define (pi-guard-disabled?)
      (or *guard-disabled* (%guard-cli-arg?))
    ) ;define

    (define (%extension-dir? dir)
      (and (path-dir? dir) (not (path-exists? (path-join dir "gfproject.json"))))
    ) ;define

    (define (%source-tree-extension-candidates)
      (let loop
        ((roots *load-path*) (acc '()))
        (if (null? roots)
          (reverse acc)
          (let* ((root (path-absolute (path (car roots))))
                 (gfcode-dir (path-join root "gfcode"))
                 (domain-lib? (%domain-lib-root? root (%project-domain-roots root) %normalize-path)
                 ) ;domain-lib?
                 (next-acc (if (and (%extension-dir? gfcode-dir) (not domain-lib?))
                             (cons gfcode-dir acc)
                             acc
                           ) ;if
                 ) ;next-acc
                ) ;
            (loop (cdr roots) (%dedup-paths next-acc %normalize-path))
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

    (define (pi-default-builtin-extensions-dir)
      (let ((env-dir (get-environment-variable "PI_BUILTIN_EXTENSIONS_DIR")))
        (if
          (and (string? env-dir) (not (string-null? (string-trim-both env-dir))))
          env-dir
          (let* ((candidates (append (%source-tree-extension-candidates)
                               (list (path ".gf/gfcode") (path "../.gf/gfcode"))
                             ) ;append
                 ) ;candidates
                 (found
                   (find (lambda (c) (and (path-exists? c) (path-dir? c))) candidates)
                 ) ;found
                ) ;
            (if found (path->string (path-resolve found)) ".gf/gfcode")
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

    (define (%normalize-path p)
      (let* ((abs-p (path-absolute (path p))) (parts (vector->list (path-parts abs-p))))
        (let loop
          ((rest parts) (acc '()))
          (cond
           ((null? rest) (path-as-posix (path-from-parts (list->vector (reverse acc)))))
           ((or (string=? (car rest) ".") (string-null? (car rest))) (loop (cdr rest) acc))
           ((string=? (car rest) "..")
            (if (or (null? acc) (<= (length acc) 1))
              (loop (cdr rest) acc)
              (loop (cdr rest) (cdr acc))
            ) ;if
           ) ;
           (else (loop (cdr rest) (cons (car rest) acc)))
          ) ;cond
        ) ;let
      ) ;let*
    ) ;define

    (define (%path-relative-to root target)
      (let* ((root-str (%normalize-path root))
             (target-str (%normalize-path target))
             (prefix (string-append root-str "/"))
            ) ;
        (if (string-starts? target-str prefix)
          (substring target-str (string-length prefix) (string-length target-str))
          #f
        ) ;if
      ) ;let*
    ) ;define

    (define (%library-name root path-str)
      (let ((relative (%path-relative-to root path-str)))
        (if (and relative (string-ends? relative ".scm"))
          (map string->symbol
            (string-split (substring relative 0 (- (string-length relative) 4)) "/")
          ) ;map
          #f
        ) ;if
      ) ;let
    ) ;define

    (define (%library-entry root path-str)
      (let ((name (%library-name root path-str)))
        (and name
          (list (cons 'type 'library)
            (cons 'name name)
            (cons 'root (%normalize-path root))
            (cons 'path (%normalize-path path-str))
          ) ;list
        ) ;and
      ) ;let
    ) ;define

    (define (%package-index-path? root path-str)
      (let* ((p (path path-str)) (dir (path-parent p)))
        (and (string=? (path-name p) "index.scm")
          (not (string=? (%normalize-path dir) (%normalize-path root)))
        ) ;and
      ) ;let*
    ) ;define

    (define (%valid-library-file? name)
      (and (not (string-null? name))
        (not (char=? (string-ref name 0) #\.))
        (string-ends? name ".scm")
      ) ;and
    ) ;define

    (define (%scan-library-tree root relative)
      (let ((dir (if (string-null? relative) (path root) (path-join (path root) relative)))
           ) ;
        (if (not (and (path-exists? dir) (path-dir? dir)))
          '()
          (let ((names
                  (catch #t
                    (lambda () (vector->list (listdir (path->string dir))))
                    (lambda args '())
                  ) ;catch
                ) ;names
               ) ;
            (append-map
              (lambda (name)
                (let* ((child-relative (if (string-null? relative) name (string-append relative "/" name))
                       ) ;child-relative
                       (child (path-join dir name))
                      ) ;
                  (cond
                   ((path-file? child)
                    (if (%valid-library-file? name) (list (%normalize-path child)) '())
                   ) ;
                   ((and (path-dir? child)
                      (not (string-null? name))
                      (not (char=? (string-ref name 0) #\.))
                    ) ;and
                    (%scan-library-tree root child-relative)
                   ) ;
                   (else '())
                  ) ;cond
                ) ;let*
              ) ;lambda
              (list-sort string<? names)
            ) ;append-map
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    (define (%path-under? path dir)
      (let ((prefix (string-append dir "/")))
        (string-starts? path prefix)
      ) ;let
    ) ;define

    (define (%filter-package-files root files package-dirs)
      (filter
        (lambda (p)
          (or (%package-index-path? root p)
            (not (any (lambda (d) (%path-under? p d)) package-dirs))
          ) ;or
        ) ;lambda
        files
      ) ;filter
    ) ;define

    (define (pi-scan-extension-dir dir)
      (let ((root (%normalize-path dir)))
        (if (and (path-exists? (path root)) (path-dir? (path root)))
          (let* ((files (%scan-library-tree root ""))
                 (package-dirs
                   (map
                     (lambda (p) (%normalize-path (path-parent (path p))))
                     (filter (lambda (p) (%package-index-path? root p)) files)
                   ) ;map
                 ) ;package-dirs
                 (effective (%filter-package-files root files package-dirs))
                ) ;
            (filter pair?
              (map
                (lambda (p) (%library-entry (path-parent (path root)) p))
                effective
              ) ;map
            ) ;filter
          ) ;let*
          '()
        ) ;if
      ) ;let
    ) ;define

    (define (%extension-key entry)
      (let ((name
              (cond
               ((pair? entry) (cond ((assq 'name entry) => cdr) (else #f)))
               (else #f)
              ) ;cond
            ) ;name
           ) ;
        (if (and (pair? name) (eq? (car name) 'gfcode))
          (string-join (map symbol->string (cdr name)) "/")
          (string-join (map symbol->string name) "/")
        ) ;if
      ) ;let
    ) ;define

    (define (%guard-extension? entry)
      (let ((name
              (cond
               ((pair? entry) (cond ((assq 'name entry) => cdr) (else #f)))
               (else #f)
              ) ;cond
            ) ;name
           ) ;
        (equal? name '(gfcode guard index))
      ) ;let
    ) ;define

    (define (%protected-extension? key protected-names)
      (let loop
        ((rest protected-names))
        (cond ((null? rest) #f)
              ((string=? key (car rest)) #t)
              (else (loop (cdr rest)))
        ) ;cond
      ) ;let
    ) ;define

    (define (%find-existing-entry key result)
      (let loop
        ((rest result))
        (cond ((null? rest) #f)
              ((string=? key (%extension-key (car rest))) (car rest))
              (else (loop (cdr rest)))
        ) ;cond
      ) ;let
    ) ;define

    (define (%merge-extension-layer entries new-entries protected-names)
      (let ((result entries) (valid (filter pair? new-entries)))
        (for-each
          (lambda (entry)
            (let ((key (%extension-key entry)))
              (when (and key (not (%protected-extension? key protected-names)))
                (let ((existing (%find-existing-entry key result)))
                  (if existing
                    (begin
                      (set-car! existing (car entry))
                      (set-cdr! existing (cdr entry))
                    ) ;begin
                    (set! result (append result (list entry)))
                  ) ;if
                ) ;let
              ) ;when
            ) ;let
          ) ;lambda
          valid
        ) ;for-each
        result
      ) ;let
    ) ;define

    (define (%config-library-root)
      (let ((config-dir (path (gf-get-config-dir))))
        (if (string=? (path-name config-dir) "agent")
          (path-parent config-dir)
          config-dir
        ) ;if
      ) ;let
    ) ;define

    (define (pi-discover-extensions . options)
      (let* ((builtin-option (if (memq ':builtin-dir options)
                               (pi-keyword-value :builtin-dir options #f)
                               (pi-default-builtin-extensions-dir)
                             ) ;if
             ) ;builtin-option
             (builtin-dir
               (if (string=? (path-name (path builtin-option)) "gfcode")
                 builtin-option
                 (path-join (path builtin-option) "gfcode")
               ) ;if
             ) ;builtin-dir
             (cwd-dir (pi-keyword-value :cwd options (getcwd)))
             (project-root (%find-project-root cwd-dir))
             (project-base (if project-root project-root (path cwd-dir)))
             (project-gfcode-dir (path-join project-base ".gf" "gfcode"))
             (include-builtin? (pi-keyword-value ':include-builtin? options #t))
             (user-entries (pi-scan-extension-dir (path-join (%config-library-root) "gfcode"))
             ) ;user-entries
             (project-entries (pi-scan-extension-dir project-gfcode-dir))
             (builtin-dirs
               (%dedup-paths (if include-builtin?
                               (%resolve-builtin-dirs builtin-dir
                                 (%source-tree-extension-candidates)
                                 project-root
                               ) ;%resolve-builtin-dirs
                               '()
                             ) ;if
                 %normalize-path
               ) ;%dedup-paths
             ) ;builtin-dirs
             (builtin-entries (append-map pi-scan-extension-dir builtin-dirs))
             (builtin-is-project? (string=? (%normalize-path builtin-dir) (%normalize-path project-gfcode-dir))
             ) ;builtin-is-project?
             (protected-names '())
             (builtin-layer (%merge-extension-layer '() builtin-entries '()))
             (user-layer (%merge-extension-layer builtin-layer user-entries protected-names))
             (project-layer (%merge-extension-layer user-layer
                              (if builtin-is-project? '() project-entries)
                              protected-names
                            ) ;%merge-extension-layer
             ) ;project-layer
            ) ;
        (if (pi-guard-disabled?)
          (filter (lambda (entry) (not (%guard-extension? entry))) project-layer)
          project-layer
        ) ;if
      ) ;let*
    ) ;define

  ) ;begin
) ;define-library
