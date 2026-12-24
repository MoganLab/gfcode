;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi code core extensions loader)
  (import (scheme base)
    (scheme load)
    (scheme eval)
    (liii string)
    (liii list)
    (liii path)
    (liii pi code core extensions types)
    (liii pi ai log)
  ) ;import
  (export pi-load-extension pi-load-extensions pi-load-results-success-count
    pi-load-results-failed-count
  ) ;export
  (begin

    (define (%entry-field entry key)
      (cond ((assq key entry) => cdr)
            (else #f)
      ) ;cond
    ) ;define

    (define (%extension-entry entry)
      (if (and (pair? entry) (eq? (%entry-field entry 'type) 'library))
        entry
        (let* ((path-str (if (path? entry) (path->string entry) entry))
               (p (path path-str))
               (filename (path-name p))
               (stem
                 (if (string-ends? filename ".scm")
                   (substring filename 0 (- (string-length filename) 4))
                   filename
                 ) ;if
               ) ;stem
               (parent-dir (path-parent p))
               (index? (string=? stem "index"))
               (name
                 (if index?
                   (list 'gfcode (string->symbol (path-name parent-dir)) 'index)
                   (list 'gfcode (string->symbol stem))
                 ) ;if
               ) ;name
               (root (if index? (path-parent (path-parent parent-dir)) (path-parent parent-dir))
               ) ;root
              ) ;
          (list (cons 'type 'library)
            (cons 'name name)
            (cons 'root (path->string (path-resolve root)))
            (cons 'path (path->string (path-resolve p)))
          ) ;list
        ) ;let*
      ) ;if
    ) ;define

    (define (%call-with-library-root root thunk)
      (let ((saved-load-path *load-path*))
        (dynamic-wind
          (lambda ()
            (set! *load-path*
              (cons root (remove (lambda (p) (string=? p root)) *load-path*))
            ) ;set!
          ) ;lambda
          thunk
          (lambda () (set! *load-path* saved-load-path))
        ) ;dynamic-wind
      ) ;let
    ) ;define

    (define (%import-extension-factory library-name)
      (eval 'extension (environment library-name))
    ) ;define

    (define (%call-factory factory api ctx)
      (if (and ctx (aritable? factory 2)) (factory api ctx) (factory api))
    ) ;define

    (define (%load-library-extension entry api ctx)
      (let ((path-str (%entry-field entry 'path))
            (root (%entry-field entry 'root))
            (library-name (%entry-field entry 'name))
           ) ;
        (%call-with-library-root root
          (lambda ()
            (load path-str)
            (let ((factory (%import-extension-factory library-name)))
              (if (procedure? factory)
                (%call-factory factory api ctx)
                (value-error "Extension must export an extension procedure")
              ) ;if
            ) ;let
          ) ;lambda
        ) ;%call-with-library-root
      ) ;let
    ) ;define

    (define (%register-library-root! root)
      (let ((root-str (path->string (path-resolve (path root)))))
        (unless (member root-str *load-path*)
          (set! *load-path* (append *load-path* (list root-str)))
        ) ;unless
      ) ;let
    ) ;define

    (define (%format-error-args fmt rest)
      (let loop
        ((chars (string->list fmt)) (vals rest) (acc '()))
        (cond ((null? chars) (list->string (reverse acc)))
              ((and (char=? (car chars) #\~) (pair? (cdr chars)))
               (let ((spec (cadr chars)))
                 (if (or (char=? spec #\A) (char=? spec #\S) (char=? spec #\D))
                   (loop (cddr chars)
                     (if (pair? vals) (cdr vals) '())
                     (append
                       (reverse
                         (string->list (if (pair? vals) (object->string (car vals)) ""))
                       ) ;reverse
                       acc
                     ) ;append
                   ) ;loop
                   (loop (cdr chars) vals (cons (car chars) acc))
                 ) ;if
               ) ;let
              ) ;
              (else (loop (cdr chars) vals (cons (car chars) acc)))
        ) ;cond
      ) ;let
    ) ;define

    (define (%error-args->string args)
      (catch #t
        (lambda ()
          (if (and (pair? args) (string? (car args)))
            (%format-error-args (car args) (cdr args))
            (object->string args)
          ) ;if
        ) ;lambda
        (lambda _ (object->string args))
      ) ;catch
    ) ;define

    (define (%log-extension-error! path-str message)
      (catch #t
        (lambda ()
          (pi-log-error! (string-append "extension-load path=" path-str " error=\"" message "\"")
          ) ;pi-log-error!
        ) ;lambda
        (lambda args #f)
      ) ;catch
    ) ;define

    (define (pi-load-extension entry api . opt-context)
      (let* ((ctx (if (pair? opt-context) (car opt-context) #f))
             (api-obj (if (extension-api? api) api (make-extension-api api)))
             (desc (%extension-entry entry))
             (path-str (%entry-field desc 'path))
             (err-p (if (defined? '*stderr*) *stderr* (current-error-port)))
            ) ;
        (catch #t
          (lambda ()
            (let ((value (%load-library-extension desc api-obj ctx)))
              (%register-library-root! (%entry-field desc 'root))
              (list (cons 'status 'ok) (cons 'path path-str) (cons 'value value))
            ) ;let
          ) ;lambda
          (lambda (key . args)
            (let ((message (string-append (object->string key) ": " (%error-args->string args)))
                  (log-file (path->string (pi-log-file-path)))
                 ) ;
              (%log-extension-error! path-str message)
              (display (string-append "[WARN] failed to load extension " path-str ": ") err-p)
              (display message err-p)
              (newline err-p)
              (when (pi-log-enabled?)
                (display (string-append "[WARN] error log: " log-file) err-p)
                (newline err-p)
              ) ;when
              (list (cons 'status 'error) (cons 'path path-str) (cons 'error message))
            ) ;let
          ) ;lambda
        ) ;catch
      ) ;let*
    ) ;define

    (define (pi-load-extensions entries api . opt-context)
      (let* ((ctx (if (pair? opt-context) (car opt-context) #f))
             (results
               (map (lambda (entry)
                      (if ctx (pi-load-extension entry api ctx) (pi-load-extension entry api))
                    ) ;lambda
                 (if (list? entries) entries '())
               ) ;map
             ) ;results
             (total (length results))
             (success
               (count
                 (lambda (r) (eq? (cdr (assq 'status r)) 'ok))
                 results
               ) ;count
             ) ;success
             (failed (- total success))
            ) ;
        (list (cons 'total total)
          (cons 'success success)
          (cons 'failed failed)
          (cons 'results results)
        ) ;list
      ) ;let*
    ) ;define

    (define (pi-load-results-success-count report)
      (if (pair? report) (cond ((assq 'success report) => cdr) (else 0)) 0)
    ) ;define

    (define (pi-load-results-failed-count report)
      (if (pair? report) (cond ((assq 'failed report) => cdr) (else 0)) 0)
    ) ;define

  ) ;begin
) ;define-library
