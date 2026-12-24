;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; 写目标静态分析上下文：cwd 与变量的无副作用跟踪、词节点展开、
;; 路径规范化与重定向目标解析。供 (gfcode guard walker) 在遍历 sh-stem 时
;; 确定重定向写目标的实际落点，不执行命令、不修改真实环境。

(define-library (gfcode guard walk-ctx)
  (import (scheme base)
    (scheme char)
    (liii error)
    (liii os)
    (liii path)
    (srfi srfi-13)
    (gfcode guard path-match)
  ) ;import
  (export unknown-write-target make-ctx ctx-cwd ctx-cwd-known? ctx-set-cwd!
    ctx-set-cwd-unknown! ctx-put-var! ctx-snapshot ctx-restore!
    ctx-join-snapshots! snapshot-equal? ctx-mark-all-vars-unknown!
    expand-word-to-string resolve-path-string resolve-entry-path-string
    resolve-path-word null-device? redirect-target-stdout? redirect-write-target
    home-dir tilde-command-name assignment-word? env-command-args apply-cd!
  ) ;export
  (begin

    (define unknown-write-target 'unknown-write-target)

    (define (make-ctx cwd)
      (vector cwd #t '())
    ) ;define

    (define (ctx-cwd ctx)
      (vector-ref ctx 0)
    ) ;define

    (define (ctx-cwd-known? ctx)
      (vector-ref ctx 1)
    ) ;define

    (define (ctx-vars ctx)
      (vector-ref ctx 2)
    ) ;define

    (define (ctx-set-cwd! ctx cwd)
      (vector-set! ctx 0 cwd)
      (vector-set! ctx 1 #t)
    ) ;define

    (define (ctx-set-cwd-unknown! ctx)
      (vector-set! ctx 1 #f)
    ) ;define

    (define (ctx-mark-all-vars-unknown! ctx)
      (for-each (lambda (e) (set-cdr! e #f)) (ctx-vars ctx))
    ) ;define

    (define (ctx-put-var! ctx name val)
      (let ((entry (assoc name (ctx-vars ctx))))
        (if entry
          (set-cdr! entry val)
          (vector-set! ctx 2 (cons (cons name val) (ctx-vars ctx)))
        ) ;if
      ) ;let
    ) ;define

    (define (copy-vars vars)
      (map (lambda (e) (cons (car e) (cdr e))) vars)
    ) ;define

    (define (ctx-snapshot ctx)
      (vector (ctx-cwd ctx) (ctx-cwd-known? ctx) (copy-vars (ctx-vars ctx)))
    ) ;define

    (define (ctx-restore! ctx snap)
      (vector-set! ctx 0 (vector-ref snap 0))
      (vector-set! ctx 1 (vector-ref snap 1))
      (vector-set! ctx 2 (copy-vars (vector-ref snap 2)))
    ) ;define

    (define (snapshot-equal? a b)
      (and (eq? (vector-ref a 1) (vector-ref b 1))
        (or (not (vector-ref a 1)) (string=? (vector-ref a 0) (vector-ref b 0)))
        (vars-set-equal? (vector-ref a 2) (vector-ref b 2))
      ) ;and
    ) ;define

    (define (vars-set-equal? va vb)
      (and (= (length va) (length vb))
        (every
          (lambda (e) (let ((b (assoc (car e) vb))) (and b (equal? (cdr e) (cdr b)))))
          va
        ) ;every
      ) ;and
    ) ;define

    (define (ctx-join-snapshots! ctx snaps)
      (unless (null? snaps)
        (let ((first (car snaps)) (rest (cdr snaps)))
          (let loop-cwd
            ((s rest) (cwd (vector-ref first 0)) (known (vector-ref first 1)))
            (cond ((not known) (ctx-set-cwd-unknown! ctx))
                  ((null? s) (if known (ctx-set-cwd! ctx cwd) (ctx-set-cwd-unknown! ctx)))
                  ((not (vector-ref (car s) 1)) (loop-cwd (cdr s) cwd #f))
                  ((not (string=? (vector-ref (car s) 0) cwd)) (loop-cwd (cdr s) cwd #f))
                  (else (loop-cwd (cdr s) cwd known))
            ) ;cond
          ) ;let
          (let ((all-vars
                  (apply append (map (lambda (s) (copy-vars (vector-ref s 2))) snaps))
                ) ;all-vars
               ) ;
            (let loop-var
              ((names (delete-duplicate-names (map car all-vars))))
              (unless (null? names)
                (let ((name (car names)))
                  (ctx-put-var! ctx name (joined-var-value snaps (collect-var-values name snaps)))
                ) ;let
                (loop-var (cdr names))
              ) ;unless
            ) ;let
          ) ;let
        ) ;let
      ) ;unless
    ) ;define

    (define (collect-var-values name snaps)
      (let collect
        ((ss snaps) (acc '()))
        (cond ((null? ss) (reverse acc))
              (else
                (let ((e (assoc name (vector-ref (car ss) 2))))
                  (collect (cdr ss) (if e (cons (cdr e) acc) acc))
                ) ;let
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define (delete-duplicate-names names)
      (let loop
        ((rest names) (seen '()) (acc '()))
        (cond ((null? rest) (reverse acc))
              ((member (car rest) seen) (loop (cdr rest) seen acc))
              (else (loop (cdr rest) (cons (car rest) seen) (cons (car rest) acc)))
        ) ;cond
      ) ;let
    ) ;define

    (define (joined-var-value snaps vals)
      (cond
       ((not (= (length vals) (length snaps))) #f)
       ((null? vals) #f)
       ((every (lambda (v) (equal? v (car vals))) (cdr vals)) (car vals))
       (else #f)
      ) ;cond
    ) ;define

    (define (home-dir)
      (let ((h (getenv (if (os-windows?) "USERPROFILE" "HOME"))))
        (and (string? h) (not (string-null? h)) h)
      ) ;let
    ) ;define

    (define (expand-word-to-string word ctx)
      (cond ((string? word) word)
            ((symbol? word) (symbol->string word))
            ((pair? word)
             (case (car word)
                   ((sh-ref)
                    (let ((name (cadr word)))
                      (cond ((assoc name (ctx-vars ctx)) => cdr)
                            (else (getenv name))
                      ) ;cond
                    ) ;let
                   ) ;
                   ((sh-tilde) (home-dir))
                   ((sh-path) (cadr word))
                   ((sh-concat)
                    (let loop
                      ((parts (cdr word)) (acc ""))
                      (if (null? parts)
                        acc
                        (let ((s (expand-word-to-string (car parts) ctx)))
                          (if s (loop (cdr parts) (string-append acc s)) #f)
                        ) ;let
                      ) ;if
                    ) ;let
                   ) ;
                   ((sh-cmd sh-proc-in) #f)
                   (else #f)
             ) ;case
            ) ;
            (else #f)
      ) ;cond
    ) ;define

    (define (resolve-path-string s ctx)
      (let ((p (path (normalize-windows-permission-path s))))
        (if (path-absolute? p)
          (path->string (path-resolve p))
          (if (ctx-cwd-known? ctx)
            (path->string
              (path-resolve (path-join (path (ctx-cwd ctx)) p))
            ) ;path->string
            unknown-write-target
          ) ;if
        ) ;if
      ) ;let
    ) ;define

    (define (resolve-entry-path-string s ctx)
      (let ((p (path (normalize-windows-permission-path s))))
        (let ((base-path
                (if (path-absolute? p)
                  p
                  (if (ctx-cwd-known? ctx) (path-join (path (ctx-cwd ctx)) p) #f)
                ) ;if
              ) ;base-path
             ) ;
          (if (not base-path)
            unknown-write-target
            (let* ((parent (path-parent base-path))
                   (name (path-name base-path))
                   (resolved-parent (path-resolve parent))
                  ) ;
              (path->string (path-join resolved-parent name))
            ) ;let*
          ) ;if
        ) ;let
      ) ;let
    ) ;define

    (define (resolve-path-word word ctx)
      (let ((s (expand-word-to-string word ctx)))
        (if (not s) unknown-write-target (resolve-path-string s ctx))
      ) ;let
    ) ;define

    (define (null-device? s)
      (and (string? s)
        (let ((t (string-downcase s)))
          (if (os-windows?)
            (or (string=? t "/dev/null") (string=? t "nul") (string=? t "\\dev\\null"))
            (string=? t "/dev/null")
          ) ;if
        ) ;let
      ) ;and
    ) ;define

    (define (redirect-target-stdout? target)
      (or (eq? target 'stdout) (equal? target ''stdout))
    ) ;define

    (define (redirect-write-target op target ctx)
      (cond ((eq? op 'sh-in) #f)
            ((and (eq? op 'sh-err) (redirect-target-stdout? target)) #f)
            (else
              (let ((s (expand-word-to-string target ctx)))
                (cond ((not s) unknown-write-target)
                      ((null-device? s) #f)
                      (else (resolve-path-string s ctx))
                ) ;cond
              ) ;let
            ) ;else
      ) ;cond
    ) ;define

    (define (tilde-head-text word)
      (cond ((eq? (car word) 'sh-tilde) "~")
            ((eq? (car word) 'sh-concat)
             (let ((parts (map tilde-head-part (cdr word))))
               (and (every string? parts) (apply string-append parts))
             ) ;let
            ) ;
            (else #f)
      ) ;cond
    ) ;define

    (define (tilde-head-part word)
      (cond ((string? word) word)
            ((symbol? word) (symbol->string word))
            ((and (pair? word) (memq (car word) '(sh-tilde sh-concat)))
             (tilde-head-text word)
            ) ;
            (else #f)
      ) ;cond
    ) ;define

    (define (tilde-command-name head)
      (and (pair? head)
        (memq (car head) '(sh-tilde sh-concat))
        (tilde-head-text head)
      ) ;and
    ) ;define

    (define (assignment-word? word)
      (and (string? word)
        (let loop
          ((chars (string->list word)) (first? #t))
          (cond ((null? chars) #f)
                ((char=? (car chars) #\=) (not first?))
                ((or (char-alphabetic? (car chars))
                   (and first? (char=? (car chars) #\_))
                   (and (not first?) (char-numeric? (car chars)))
                   (and (not first?) (char=? (car chars) #\_))
                 ) ;or
                 (loop (cdr chars) #f)
                ) ;
                (else #f)
          ) ;cond
        ) ;let
      ) ;and
    ) ;define

    (define (env-command-args args)
      (let loop
        ((rest args))
        (cond ((null? rest) '())
              ((assignment-word? (car rest)) (loop (cdr rest)))
              ((member (car rest) '("--version" "--help")) '())
              ((and (string? (car rest)) (string=? (car rest) "--")) (cdr rest))
              ((member (car rest) '("-i" "--ignore-environment")) (loop (cdr rest)))
              ((member (car rest) '("-u" "--unset"))
               (if (pair? (cdr rest))
                 (loop (cddr rest))
                 (error 'sh-guard-analysis-error "env -u requires a name")
               ) ;if
              ) ;
              ((and (string? (car rest)) (string-prefix? "--unset=" (car rest)))
               (loop (cdr rest))
              ) ;
              ((and (string? (car rest)) (string-prefix? "-" (car rest)))
               (error 'sh-guard-analysis-error "unsupported env option")
              ) ;
              (else rest)
        ) ;cond
      ) ;let
    ) ;define

    (define (apply-cd! ctx args)
      (cond
       ((null? args)
        (let ((h (home-dir)))
          (if h (ctx-set-cwd! ctx (resolve-path-string h ctx)) (ctx-set-cwd-unknown! ctx))
        ) ;let
       ) ;
       ((= (length args) 1)
        (let ((a (car args)))
          (cond ((and (string? a) (string-prefix? "-" a)) (ctx-set-cwd-unknown! ctx))
                (else
                  (let ((t (resolve-path-word a ctx)))
                    (if (eq? t unknown-write-target)
                      (ctx-set-cwd-unknown! ctx)
                      (ctx-set-cwd! ctx t)
                    ) ;if
                  ) ;let
                ) ;else
          ) ;cond
        ) ;let
       ) ;
       (else (ctx-set-cwd-unknown! ctx))
      ) ;cond
    ) ;define

  ) ;begin
) ;define-library
