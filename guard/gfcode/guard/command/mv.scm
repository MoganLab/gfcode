;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode guard command mv)
  (import (scheme base) (liii string) (gfcode guard types))
  (export parse-mv mv-permissions)
  (begin

    (define (write-permission path entry?)
      (make-sh-guard-permission 'write path entry?)
    ) ;define

    (define (finish target-directory target-given? no-target? sources backup? suffix)
      (list (cons 'target-directory target-directory)
        (cons 'target-given? target-given?)
        (cons 'no-target? no-target?)
        (cons 'sources (reverse sources))
        (cons 'backup? backup?)
        (cons 'suffix suffix)
      ) ;list
    ) ;define

    (define (parse-loop args target-directory target-given? no-target? sources
              backup? suffix
            ) ;parse-loop
      (cond ((null? args)
             (finish target-directory target-given? no-target? sources backup? suffix)
            ) ;
            ((not (string? (car args)))
             (parse-loop (cdr args)
               target-directory
               target-given?
               no-target?
               (cons (car args) sources)
               backup?
               suffix
             ) ;parse-loop
            ) ;
            ((string=? (car args) "--")
             (finish target-directory
               target-given?
               no-target?
               (append (reverse (cdr args)) sources)
               backup?
               suffix
             ) ;finish
            ) ;
            ((string-starts? (car args) "--target-directory=")
             (parse-loop (cdr args)
               (string-remove-prefix (car args) "--target-directory=")
               #t
               no-target?
               sources
               backup?
               suffix
             ) ;parse-loop
            ) ;
            ((string=? (car args) "--target-directory")
             (if (pair? (cdr args))
               (parse-loop (cddr args) (cadr args) #t no-target? sources backup? suffix)
               (finish target-directory #t no-target? sources backup? suffix)
             ) ;if
            ) ;
            ((string=? (car args) "--no-target-directory")
             (parse-loop (cdr args) target-directory target-given? #t sources backup? suffix)
            ) ;
            ((string=? (car args) "--backup")
             (parse-loop (cdr args)
               target-directory
               target-given?
               no-target?
               sources
               #t
               suffix
             ) ;parse-loop
            ) ;
            ((string-starts? (car args) "--backup=")
             (parse-loop (cdr args)
               target-directory
               target-given?
               no-target?
               sources
               #t
               suffix
             ) ;parse-loop
            ) ;
            ((string=? (car args) "--suffix")
             (if (pair? (cdr args))
               (parse-loop (cddr args)
                 target-directory
                 target-given?
                 no-target?
                 sources
                 #t
                 (cadr args)
               ) ;parse-loop
               (finish target-directory target-given? no-target? sources #t suffix)
             ) ;if
            ) ;
            ((string-starts? (car args) "--suffix=")
             (parse-loop (cdr args)
               target-directory
               target-given?
               no-target?
               sources
               #t
               (string-remove-prefix (car args) "--suffix=")
             ) ;parse-loop
            ) ;
            ((string=? (car args) "-")
             (parse-loop (cdr args)
               target-directory
               target-given?
               no-target?
               (cons (car args) sources)
               backup?
               suffix
             ) ;parse-loop
            ) ;
            ((string-starts? (car args) "-")
             (parse-short-cluster (car args)
               (cdr args)
               target-directory
               target-given?
               no-target?
               sources
               backup?
               suffix
             ) ;parse-short-cluster
            ) ;
            (else (parse-loop (cdr args)
                    target-directory
                    target-given?
                    no-target?
                    (cons (car args) sources)
                    backup?
                    suffix
                  ) ;parse-loop
            ) ;else
      ) ;cond
    ) ;define

    (define (parse-short-cluster arg rest target-directory target-given?
              no-target? sources backup? suffix
            ) ;parse-short-cluster
      (let ((letters (string-remove-prefix arg "-")))
        (if (string=? letters "")
          (parse-loop rest target-directory target-given? no-target? sources
            backup? suffix
          ) ;parse-loop
          (let* ((head (string-ref letters 0))
                 (tail (substring letters 1 (string-length letters)))
                ) ;
            (cond
             ((string=? (string head) "t")
              (if (string=? tail "")
                (if (pair? rest)
                  (parse-loop (cdr rest) (car rest) #t no-target? sources backup? suffix)
                  (finish target-directory #t no-target? sources backup? suffix)
                ) ;if
                (parse-loop rest tail #t no-target? sources backup? suffix)
              ) ;if
             ) ;
             ((string=? (string head) "T")
              (if (string=? tail "")
                (parse-loop rest target-directory target-given? #t sources backup? suffix)
                (parse-short-cluster (string-append "-" tail)
                  rest
                  target-directory
                  target-given?
                  #t
                  sources
                  backup?
                  suffix
                ) ;parse-short-cluster
              ) ;if
             ) ;
             ((string=? (string head) "b")
              (if (string=? tail "")
                (parse-loop rest target-directory target-given? no-target? sources #t suffix)
                (parse-short-cluster (string-append "-" tail)
                  rest
                  target-directory
                  target-given?
                  no-target?
                  sources
                  #t
                  suffix
                ) ;parse-short-cluster
              ) ;if
             ) ;
             ((string=? (string head) "S")
              (if (string=? tail "")
                (if (pair? rest)
                  (parse-loop (cdr rest)
                    target-directory
                    target-given?
                    no-target?
                    sources
                    #t
                    (car rest)
                  ) ;parse-loop
                  (finish target-directory target-given? no-target? sources #t suffix)
                ) ;if
                (parse-loop rest target-directory target-given? no-target? sources #t tail)
              ) ;if
             ) ;
             (else (parse-short-cluster (string-append "-" tail)
                     rest
                     target-directory
                     target-given?
                     no-target?
                     sources
                     backup?
                     suffix
                   ) ;parse-short-cluster
             ) ;else
            ) ;cond
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

    (define (parse-mv argv)
      (parse-loop argv #f #f #f '() #f #f)
    ) ;define

    (define (assoc-ref key alist)
      (let ((e (assq key alist)))
        (if e (cdr e) #f)
      ) ;let
    ) ;define

    (define (mv-target-directory parsed)
      (assoc-ref 'target-directory parsed)
    ) ;define

    (define (mv-target-given? parsed)
      (assoc-ref 'target-given? parsed)
    ) ;define

    (define (mv-no-target? parsed)
      (assoc-ref 'no-target? parsed)
    ) ;define

    (define (mv-sources parsed)
      (or (assoc-ref 'sources parsed) '())
    ) ;define

    (define (mv-backup? parsed)
      (assoc-ref 'backup? parsed)
    ) ;define

    (define (mv-suffix parsed)
      (let ((s (assoc-ref 'suffix parsed)))
        (if (string? s) s "~")
      ) ;let
    ) ;define

    ;; mv 会移除原路径，源与目的地都属于写操作：各自产生一条写权限。
    ;; -t/--target-directory 指定目录时（含目录动态）：写目标为该目录，源仍按原路径计。
    ;; 无 -t 时：多源末参数为目的地，其余为源；单源无目的地则目的地不可定，源仍计入。
    ;; 任意动态路径标记 unknown-write-target，交由 policy fail-closed。
    (define (mv-permissions parsed)
      (let ((target-dir (mv-target-directory parsed))
            (target-given? (mv-target-given? parsed))
            (sources (mv-sources parsed))
            (backup? (mv-backup? parsed))
            (suffix (mv-suffix parsed))
           ) ;
        (let ((source-perms
                (map
                  (lambda (s) (write-permission (if (string? s) s 'unknown-write-target) #t))
                  sources
                ) ;map
              ) ;source-perms
              (backup-perms
                (lambda (dest)
                  (if backup?
                    (list (write-permission (if (string? dest) (string-append dest suffix) 'unknown-write-target)
                            #f
                          ) ;write-permission
                    ) ;list
                    '()
                  ) ;if
                ) ;lambda
              ) ;backup-perms
             ) ;
          (cond
           ((string? target-dir)
            (append (backup-perms target-dir)
              (cons (write-permission target-dir #f) source-perms)
            ) ;append
           ) ;
           (target-given? (append (backup-perms #f)
                            (cons (write-permission 'unknown-write-target #f) source-perms)
                          ) ;append
           ) ;target-given?
           ((null? sources)
            (if backup?
              (list (write-permission 'unknown-write-target #f))
              (list (write-permission 'unknown-write-target #f))
            ) ;if
           ) ;
           ((null? (cdr sources))
            (append (backup-perms #f)
              (list (write-permission 'unknown-write-target #f)
                (write-permission (if (string? (car sources)) (car sources) 'unknown-write-target)
                  #t
                ) ;write-permission
              ) ;list
            ) ;append
           ) ;
           (else
             (let* ((rev (reverse sources)) (dest (car rev)) (srcs (reverse (cdr rev))))
               (append (backup-perms dest)
                 (cons (write-permission (if (string? dest) dest 'unknown-write-target) #f)
                   (map
                     (lambda (s) (write-permission (if (string? s) s 'unknown-write-target) #t))
                     srcs
                   ) ;map
                 ) ;cons
               ) ;append
             ) ;let*
           ) ;else
          ) ;cond
        ) ;let
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
