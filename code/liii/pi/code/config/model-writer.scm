(define-library (liii pi code config model-writer)
  (export pi-write-model-files!)
  (import (scheme base)
    (scheme char)
    (scheme file)
    (liii list)
    (liii string)
    (liii path)
    (liii path stat)
    (liii os)
    (liii json)
    (liii tempfile)
  ) ;import
  (begin
    (define (%join a b)
      (string-append a "/" b)
    ) ;define
    (define (%reject msg)
      (error 'model-write-error msg)
    ) ;define
    (define (%part? p display-name?)
      (and (> (string-length p) 0)
        (not (string-ends? p "."))
        (not (string-ends? p " "))
        (not (string-contains? p ".."))
        (string-every
          (lambda (c)
            (or (char<=? #\a c #\z)
              (char<=? #\A c #\Z)
              (char<=? #\0 c #\9)
              (memv c '(#\- #\_ #\.))
              (and display-name?
                (>= (char->integer c) 32)
                (not (= 127 (char->integer c)))
                (not (memv c (string->list "<>:\"/\\|?*")))
              ) ;and
            ) ;or
          ) ;lambda
          p
        ) ;string-every
        (not
          (member (string-upcase (car (string-split p ".")))
            '("CON" "PRN" "AUX" "NUL" "COM1" "COM2" "COM3" "COM4" "COM5" "COM6"
              "COM7" "COM8" "COM9" "LPT1" "LPT2" "LPT3" "LPT4" "LPT5" "LPT6"
              "LPT7" "LPT8" "LPT9")
          ) ;member
        ) ;not
      ) ;and
    ) ;define
    (define (%entries dir)
      (filter
        (lambda (e) (not (member e '("." ".."))))
        (vector->list (listdir dir))
      ) ;filter
    ) ;define
    ;; Enumerate instead of file-exists?: a dangling link still occupies a name.
    (define (%existing-dir parent name)
      (and parent
        (let ((match (find (lambda (s) (string-ci=? s name)) (%entries parent))))
          (and match
            (let ((p (%join parent name)))
              (unless (and (equal? match name) (path-stat-dir? (path-stat p)))
                (%reject "unsafe directory")
              ) ;unless
              p
            ) ;let
          ) ;and
        ) ;let
      ) ;and
    ) ;define
    (define (%file-id p rel complete?)
      (let ((obj (string->json (path-read-text p))))
        (unless (json-object? obj)
          (%reject "invalid model file")
        ) ;unless
        (if (json-contains-key? obj "id")
          (json-ref obj "id")
          (if complete? 'other (string-remove-suffix rel ".json"))
        ) ;if
      ) ;let
    ) ;define
    (define (%scan root prefix complete?)
      (apply append
        (map
          (lambda (name)
            (let* ((rel (string-append prefix name)) (p (%join root rel)) (st (path-stat p)))
              (cond
               ((path-stat-dir? st)
                (cons (cons rel 'directory) (%scan root (string-append rel "/") complete?))
               ) ;
               ((not (path-stat-file? st))
                (if complete? (list (cons rel 'other)) (%reject "non-regular model entry"))
               ) ;
               ((string-ends? rel ".json")
                (list
                  (cons rel
                    (if complete?
                      (catch #t (lambda () (%file-id p rel #t)) (lambda args 'other))
                      (%file-id p rel #f)
                    ) ;if
                  ) ;cons
                ) ;list
               ) ;
               (else (list (cons rel 'other)))
              ) ;cond
            ) ;let*
          ) ;lambda
          (%entries (%join root prefix))
        ) ;map
      ) ;apply
    ) ;define
    (define (%check-name entries name expected)
      (for-each
        (lambda (entry)
          (when (string-ci=? (car entry) name)
            (unless (and (equal? name (car entry)) (equal? expected (cdr entry)))
              (%reject "model path collision")
            ) ;unless
          ) ;when
        ) ;lambda
        entries
      ) ;for-each
    ) ;define
    (define (%old-files entries id target)
      (map car
        (filter
          (lambda (e) (and (equal? (cdr e) id) (not (equal? target (car e)))))
          entries
        ) ;filter
      ) ;map
    ) ;define
    (define (%plans dir models complete?)
      (let* ((base (%existing-dir dir "models"))
             (root (%existing-dir base "gfcode-go-cn"))
             (entries (if root (%scan root "" complete?) '()))
             (names entries)
             (seen '())
            ) ;
        (map
          (lambda (obj)
            (let* ((id (json-ref-string obj "id" ""))
                   (ns (json-ref-string obj "owned_by" ""))
                   (name (json-ref-string obj "name" ""))
                   (target (string-append (%join ns name) ".json"))
                  ) ;
              (when (string-null? id)
                (%reject "missing model id")
              ) ;when
              (unless (and (%part? ns #f) (%part? name #t))
                (%reject "invalid owner or model name")
              ) ;unless
              (when (member id seen)
                (%reject "duplicate batch id")
              ) ;when
              (set! seen (cons id seen))
              (%check-name names ns 'directory)
              (%check-name names target id)
              (set! names (cons (cons ns 'directory) (cons (cons target id) names)))
              (list id
                ns
                target
                (json->string (json-set obj "$schema" "https://case-lambda.org/agent/model.schema.json")
                ) ;json->string
                (%old-files entries id target)
              ) ;list
            ) ;let*
          ) ;lambda
          models
        ) ;map
      ) ;let*
    ) ;define
    (define (%replace-text! dir target text replace!)
      (let-values (((out tmp) (make-temp-file ".gf-model-" ".tmp" dir)))
        (dynamic-wind (lambda () #f)
          (lambda ()
            (display text out)
            (close-output-port out)
            (unless (replace! tmp target)
              (error "replace failed")
            ) ;unless
          ) ;lambda
          (lambda ()
            (when (output-port-open? out)
              (close-output-port out)
            ) ;when
            (when (file-exists? tmp)
              (delete-file tmp)
            ) ;when
          ) ;lambda
        ) ;dynamic-wind
      ) ;let-values
    ) ;define
    (define (%commit root plan replace! clean!)
      (let ((dir (%join root (cadr plan))) (target (%join root (caddr plan))))
        (path-mkdir dir :parents #t :exist-ok #t)
        (%replace-text! dir target (list-ref plan 3) replace!)
        (for-each
          (lambda (rel) (unless (clean! (%join root rel)) (error "cleanup failed")))
          (list-ref plan 4)
        ) ;for-each
      ) ;let
    ) ;define
    (define (%enabled-ids models)
      (unless (and (vector? models) (every string? (vector->list models)))
        (%reject "expected model id array in provider config")
      ) ;unless
      (vector->list models)
    ) ;define
    (define (%prune-allowlist! dir ids)
      (let* ((base (%join dir "models")) (p (%join base "gfcode-go-cn.json")))
        (when (file-exists? p)
          (unless (path-stat-file? (path-stat p))
            (%reject "unsafe provider config")
          ) ;unless
          (let ((obj (string->json (path-read-text p))))
            (when (json-contains-key? obj "models")
              (let* ((enabled (%enabled-ids (json-ref obj "models")))
                     (kept (filter (lambda (id) (member id ids)) enabled))
                    ) ;
                (unless (equal? kept enabled)
                  (%replace-text! base
                    p
                    (json->string (json-set obj "models" (list->vector kept)) :indent 2)
                    g_rename
                  ) ;%replace-text!
                ) ;unless
              ) ;let*
            ) ;when
          ) ;let
        ) ;when
      ) ;let*
    ) ;define
    ;; %scan lists each directory before its children. Re-read in reverse order.
    (define (%prune! dir ids clean!)
      (let* ((base (%existing-dir dir "models"))
             (root (%existing-dir base "gfcode-go-cn"))
             (entries (if root (%scan root "" #t) '()))
            ) ;
        (for-each
          (lambda (e)
            (when
              (and (string? (cdr e)) (not (string-null? (cdr e))) (not (member (cdr e) ids)))
              (unless (clean! (%join root (car e)))
                (error "cleanup failed")
              ) ;unless
            ) ;when
          ) ;lambda
          entries
        ) ;for-each
        (for-each
          (lambda (e)
            (when (eq? 'directory (cdr e))
              (let ((p (%join root (car e))))
                (when (null? (%entries p))
                  (unless (rmdir p)
                    (error "directory cleanup failed")
                  ) ;unless
                ) ;when
              ) ;let
            ) ;when
          ) ;lambda
          (reverse entries)
        ) ;for-each
        (%prune-allowlist! dir ids)
      ) ;let*
    ) ;define
    (define* (pi-write-model-files! config-dir
               models
               (replace! g_rename)
               (clean! delete-file)
               (complete? #f)
             ) ;pi-write-model-files!
      (unless (vector? models)
        (%reject "expected model array")
      ) ;unless
      (let* ((plans
               (if (zero? (vector-length models))
                 '()
                 (catch #t
                   (lambda () (%plans config-dir (vector->list models) complete?))
                   (lambda args (%reject "model file preflight failed"))
                 ) ;catch
               ) ;if
             ) ;plans
             (root (%join config-dir "models/gfcode-go-cn"))
            ) ;
        (let loop
          ((todo plans) (done '()))
          (if (null? todo)
            (let ((failed
                    (and complete?
                      (catch #t
                        (lambda () (%prune! config-dir done clean!) #f)
                        (lambda args 'cleanup)
                      ) ;catch
                    ) ;and
                  ) ;failed
                 ) ;
              `((completed . ,(reverse done)) (failed . ,failed))
            ) ;let
            (let* ((plan (car todo))
                   (id (car plan))
                   (ok (catch #t (lambda () (%commit root plan replace! clean!) #t) (lambda args #f))
                   ) ;ok
                  ) ;
              (if ok
                (loop (cdr todo) (cons id done))
                `((completed . ,(reverse done)) (failed . ,id))
              ) ;if
            ) ;let*
          ) ;if
        ) ;let
      ) ;let*
    ) ;define*
  ) ;begin
) ;define-library
