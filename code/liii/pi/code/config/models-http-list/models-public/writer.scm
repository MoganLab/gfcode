(define-library (liii pi code config models-http-list models-public writer)
  (export %write-models! %replace-text! %part? %existing-dir %entries
    %stable-name %display-name %rename! %strict-entries
  ) ;export
  (import (scheme base)
    (scheme char)
    (liii hashlib)
    (scheme file)
    (liii list)
    (liii string)
    (liii path)
    (liii path stat)
    (liii os)
    (liii json)
    (liii tempfile)
    (liii pi ai auth storage)
  ) ;import
  (begin
    (define %rename! %atomic-rename!)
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
          (if (eq? complete? #t) 'other (string-remove-suffix rel ".json"))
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
                    (if (eq? complete? #t)
                      (catch #t (lambda () (%file-id p rel #t)) (lambda args 'other))
                      (%file-id p rel complete?)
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
    (define (%strict-entries root)
      (let ((entries (%scan root "" 'strict)) (ids '()))
        (for-each
          (lambda (e)
            (unless (memq (cdr e) '(directory other))
              (unless
                (and (string? (cdr e)) (not (string-null? (cdr e))) (not (member (cdr e) ids)))
                (%reject "Invalid or duplicate model id")
              ) ;unless
              (set! ids (cons (cdr e) ids))
            ) ;unless
          ) ;lambda
          entries
        ) ;for-each
        entries
      ) ;let
    ) ;define
    (define (entries-for root mode)
      (cond ((not root) '())
            ((eq? mode 'strict) (%strict-entries root))
            (else (%scan root "" mode))
      ) ;cond
    ) ;define
    (define (with-overrides row root rel)
      (let ((old (string->json (path-read-text (%join root rel)))))
        (let loop
          ((keys '("api" "baseUrl" "headers" "compat")) (obj row))
          (if (null? keys)
            obj
            (loop (cdr keys)
              (if (json-contains-key? old (car keys))
                (cons (cons (car keys) (json-ref old (car keys))) obj)
                obj
              ) ;if
            ) ;loop
          ) ;if
        ) ;let
      ) ;let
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
    (define (%plans dir provider models complete? naming)
      (let* ((base (%existing-dir dir "models"))
             (root (%existing-dir base provider))
             (entries (entries-for root complete?))
             (names entries)
             (seen '())
            ) ;
        (map
          (lambda (obj)
            (let* ((id (json-ref-string obj "id" ""))
                   (target (naming obj (if (eq? complete? 'strict) names entries)))
                   (row (if (and (eq? complete? 'strict) (assoc target entries))
                          (with-overrides obj root target)
                          obj
                        ) ;if
                   ) ;row
                   (parts (string-split target "/"))
                   (ns
                     (string-join (reverse (cdr (reverse parts))) "/")
                   ) ;ns
                  ) ;
              (when (string-null? id)
                (%reject "missing model id")
              ) ;when
              (unless
                (and (every (lambda (s) (%part? s #t)) parts) (string-ends? target ".json"))
                (%reject "invalid owner or model name")
              ) ;unless
              (when (member id seen)
                (%reject "duplicate batch id")
              ) ;when
              (set! seen (cons id seen))
              (let loop
                ((prefix "") (dirs (reverse (cdr (reverse parts)))))
                (unless (null? dirs)
                  (let ((d (string-append prefix (car dirs))))
                    (%check-name names d 'directory)
                    (set! names (cons (cons d 'directory) names))
                    (loop (string-append d "/") (cdr dirs))
                  ) ;let
                ) ;unless
              ) ;let
              (%check-name names target id)
              (set! names (cons (cons target id) names))
              (list id
                ns
                target
                (json->string (json-set row "$schema" "https://case-lambda.org/agent/model.schema.json")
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
    ;; %scan lists each directory before its children. Re-read in reverse order.
    (define (%prune! dir provider ids clean! after! mode)
      (let* ((base (%existing-dir dir "models"))
             (root (%existing-dir base provider))
             (entries (entries-for root mode))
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
        (after! dir ids)
      ) ;let*
    ) ;define
    (define* (%write-models! config-dir
               provider
               naming
               after!
               current?
               models
               (replace! %rename!)
               (clean! delete-file)
               (complete? #f)
             ) ;%write-models!
      (unless (and (%part? provider #f) (vector? models))
        (%reject "expected model array")
      ) ;unless
      (let* ((plans
               (if (and (not (eq? complete? 'strict)) (zero? (vector-length models)))
                 '()
                 (catch #t
                   (lambda () (%plans config-dir provider (vector->list models) complete? naming))
                   (lambda args (%reject "model file preflight failed"))
                 ) ;catch
               ) ;if
             ) ;plans
             (root (%join (%join config-dir "models") provider))
            ) ;
        (unless (current?)
          (%reject "credential changed")
        ) ;unless
        (let loop
          ((todo plans) (done '()))
          (if (null? todo)
            (let ((failed
                    (and complete?
                      (catch #t
                        (lambda ()
                          (unless (current?)
                            (%reject "credential changed")
                          ) ;unless
                          (%prune! config-dir provider done clean! after! complete?)
                          #f
                        ) ;lambda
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
    ;; Keep the original ID in JSON. Names are single portable path components.
    (define (%display-name obj entries)
      (define id (json-ref obj "id"))
      (define old (find (lambda (e) (equal? id (cdr e))) entries))
      (define (safe-char c)
        (if (or (< (char->integer c) 32)
              (= (char->integer c) 127)
              (memv c (string->list "<>:\"/\\|?*"))
            ) ;or
          #\_
          c
        ) ;if
      ) ;define
      (define (safe-stem name)
        (let* ((s
                 (list->string (map safe-char (string->list (string-trim-both name))))
               ) ;s
               (short (substring s 0 (min 48 (string-length s))))
              ) ;
          (cond ((%part? short #t) short)
                ((string-null? short) "model")
                (else
                  (string-append "model-"
                    (list->string
                      (map
                        (lambda (c) (if (memv c '(#\. #\space)) #\_ c))
                        (string->list short)
                      ) ;map
                    ) ;list->string
                  ) ;string-append
                ) ;else
          ) ;cond
        ) ;let*
      ) ;define
      (if old
        (car old)
        (let ((stem (safe-stem (json-ref-string obj "name" id))))
          (let loop
            ((n 0))
            (let* ((suffix
                     (cond ((zero? n) "")
                           ((= n 1) (string-append "-" (substring (sha256 id) 0 12)))
                           (else (string-append "-" (number->string n)))
                     ) ;cond
                   ) ;suffix
                   (file (string-append stem suffix ".json"))
                  ) ;
              (if
                (find (lambda (e) (string-ci=? file (car e))) entries)
                (loop (+ n 1))
                file
              ) ;if
            ) ;let*
          ) ;let
        ) ;let
      ) ;if
    ) ;define
    (define (%stable-name obj entries)
      (let* ((id (json-ref obj "id")) (old (find (lambda (e) (equal? id (cdr e))) entries)))
        (if old (car old) (string-append "m-" (sha256 id) ".json"))
      ) ;let*
    ) ;define
  ) ;begin
) ;define-library
