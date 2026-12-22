;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode guard command find)
  (import (scheme base)
    (scheme char)
    (liii list)
    (liii string)
    (gfcode guard types)
  ) ;import
  (export parse-find find-permissions find-exec-commands find-walk
    bash-invocation
  ) ;export
  (begin

    (define one-operand-primaries
      '("-name" "-iname" "-path" "-ipath" "-wholename" "-iwholename" "-lname"
        "-ilname" "-regex" "-iregex" "-regextype" "-type" "-xtype" "-perm"
        "-user" "-group" "-uid" "-gid" "-links" "-inum" "-samefile" "-size"
        "-atime" "-mtime" "-ctime" "-amin" "-mmin" "-cmin" "-newer" "-anewer"
        "-cnewer" "-maxdepth" "-mindepth" "-context" "-used" "-fstype" "-printf")
    ) ;define

    (define exec-actions '("-exec" "-execdir" "-ok" "-okdir"))

    (define (analysis-error message)
      (error 'sh-guard-analysis-error message)
    ) ;define

    (define (assoc-ref key alist)
      (let ((e (assq key alist)))
        (if e (cdr e) #f)
      ) ;let
    ) ;define

    (define (one-operand? word)
      (or (member word one-operand-primaries)
        (and (string-starts? word "-newer") (= (string-length word) 8))
      ) ;or
    ) ;define

    (define (pre-path-option? word)
      (or (member word '("-H" "-L" "-P" "-D" "--"))
        (string-starts? word "-D")
        (string-starts? word "-O")
      ) ;or
    ) ;define

    (define (start-delimiter? word after-dash?)
      (or (string=? word "(")
        (string=? word "!")
        (and (not after-dash?) (or (string=? word ",") (string-starts? word "-")))
      ) ;or
    ) ;define

    (define (update-link-mode word current)
      (cond ((string=? word "-H") 'H)
            ((string=? word "-L") 'L)
            ((string=? word "-P") 'P)
            (else current)
      ) ;cond
    ) ;define

    (define (split-pre-path args link-mode starts after-dash?)
      (cond ((null? args) (values link-mode (reverse starts) '()))
            ((and (not after-dash?) (string? (car args)) (string=? (car args) "--"))
             (split-pre-path (cdr args) link-mode starts #t)
            ) ;
            ((and (string? (car args)) (string=? (car args) "-D"))
             (split-pre-path (if (pair? (cdr args)) (cddr args) '())
               link-mode
               starts
               after-dash?
             ) ;split-pre-path
            ) ;
            ((and (not after-dash?) (string? (car args)) (pre-path-option? (car args)))
             (split-pre-path (cdr args)
               (update-link-mode (car args) link-mode)
               starts
               after-dash?
             ) ;split-pre-path
            ) ;
            ((and (string? (car args)) (start-delimiter? (car args) after-dash?))
             (values link-mode (reverse starts) args)
            ) ;
            (else (split-pre-path (cdr args) link-mode (cons (car args) starts) after-dash?)
            ) ;else
      ) ;cond
    ) ;define

    (define (find-exec-end rest)
      (let loop
        ((items rest) (acc '()))
        (cond ((null? items) (analysis-error "unterminated find -exec action"))
              ((not (string? (car items))) (loop (cdr items) (cons (car items) acc)))
              ((string=? (car items) ";") (values (reverse acc) (cdr items) ";"))
              ((string=? (car items) "+") (values (reverse acc) (cdr items) "+"))
              (else (loop (cdr items) (cons (car items) acc)))
        ) ;cond
      ) ;let
    ) ;define

    (define (contains-placeholder? arg)
      (and (string? arg) (string-contains? arg "{}"))
    ) ;define

    (define (validate-plus-form argv)
      (cond
       ((or (null? argv) (not (equal? (car (reverse argv)) "{}")))
        (analysis-error "find -exec ... + requires trailing {}")
       ) ;
       ((any contains-placeholder? (reverse (cdr (reverse argv))))
        (analysis-error "find -exec ... + allows only one {}")
       ) ;
      ) ;cond
      argv
    ) ;define

    (define (parse-expr tokens link-mode starts delete? outputs execs)
      (cond
       ((null? tokens)
        (list (cons 'link-mode link-mode)
          (cons 'starts (if (null? starts) '(".") starts))
          (cons 'delete? delete?)
          (cons 'outputs (reverse outputs))
          (cons 'execs (reverse execs))
        ) ;list
       ) ;
       ((not (string? (car tokens)))
        (analysis-error "dynamic find expression primary cannot be analyzed")
       ) ;
       ((string=? (car tokens) "-follow")
        (parse-expr (cdr tokens) 'L starts delete? outputs execs)
       ) ;
       ((string=? (car tokens) "-delete")
        (parse-expr (cdr tokens) link-mode starts #t outputs execs)
       ) ;
       ((member (car tokens) '("-fprint" "-fprint0" "-fls"))
        (let ((out (if (pair? (cdr tokens)) (cadr tokens) #f)))
          (parse-expr (if (pair? (cdr tokens)) (cddr tokens) '())
            link-mode
            starts
            delete?
            (cons out outputs)
            execs
          ) ;parse-expr
        ) ;let
       ) ;
       ((string=? (car tokens) "-fprintf")
        (let* ((out (if (pair? (cdr tokens)) (cadr tokens) #f))
               (rest1 (if (pair? (cdr tokens)) (cddr tokens) '()))
               (rest (if (pair? rest1) (cdr rest1) '()))
              ) ;
          (parse-expr rest link-mode starts delete? (cons out outputs) execs)
        ) ;let*
       ) ;
       ((member (car tokens) exec-actions)
        (let-values (((argv rest term) (find-exec-end (cdr tokens))))
          (when (null? argv)
            (analysis-error "empty find -exec command")
          ) ;when
          (when (string=? term "+")
            (validate-plus-form argv)
          ) ;when
          (parse-expr rest
            link-mode
            starts
            delete?
            outputs
            (cons (list (car tokens) argv term) execs)
          ) ;parse-expr
        ) ;let-values
       ) ;
       ((one-operand? (car tokens))
        (parse-expr (if (pair? (cdr tokens)) (cddr tokens) '())
          link-mode
          starts
          delete?
          outputs
          execs
        ) ;parse-expr
       ) ;
       (else (parse-expr (cdr tokens) link-mode starts delete? outputs execs))
      ) ;cond
    ) ;define

    (define (parse-find argv)
      (let-values (((link-mode starts rest) (split-pre-path argv 'P '() #f)))
        (parse-expr rest link-mode starts #f '() '())
      ) ;let-values
    ) ;define

    (define (write-permission path entry?)
      (make-sh-guard-permission 'write path entry?)
    ) ;define

    (define (null-output? path)
      (and (string? path) (member path '("/dev/stdout"
                                         "/dev/stderr"
                                         "/dev/null")))
    ) ;define

    (define (delete-permissions parsed)
      (if (not (assoc-ref 'delete? parsed))
        '()
        (if (not (eq? (assoc-ref 'link-mode parsed) 'P))
          (list (write-permission 'unknown-write-target #t))
          (map
            (lambda (s) (write-permission (if (string? s) s 'unknown-write-target) #t))
            (assoc-ref 'starts parsed)
          ) ;map
        ) ;if
      ) ;if
    ) ;define

    (define (output-permissions parsed)
      (append-map
        (lambda (out)
          (cond ((null-output? out) '())
                ((string? out) (list (write-permission out #f)))
                (else (list (write-permission 'unknown-write-target #f)))
          ) ;cond
        ) ;lambda
        (assoc-ref 'outputs parsed)
      ) ;append-map
    ) ;define

    (define (find-permissions parsed)
      (append (delete-permissions parsed) (output-permissions parsed))
    ) ;define

    (define (path-leaf name)
      (let ((cut (or (string-index-right name #\/) (string-index-right name #\\))))
        (if cut (substring name (+ cut 1) (string-length name)) name)
      ) ;let
    ) ;define

    (define (blocked-exec-head? name)
      (and (string? name)
        (let ((base (string-downcase (path-leaf name))))
          (or (member base
                '("sh" "bash" "dash" "zsh" "ksh" "ash" "fish" "cmd" "powershell"
                  "pwsh" "sh.exe" "bash.exe" "cmd.exe" "powershell.exe"
                  "pwsh.exe")
              ) ;member
          ) ;or
        ) ;let
      ) ;and
    ) ;define

    (define (substitute-braces arg replacement)
      (cond ((not (string? arg)) #f)
            ((string=? arg "{}") replacement)
            ((string-contains? arg "{}") #f)
            (else arg)
      ) ;cond
    ) ;define

    (define (exec-command argv placeholder)
      (let ((args (map (lambda (a) (substitute-braces a placeholder)) argv)))
        (cond
         ((not (string? (car args))) (analysis-error "dynamic find -exec command name"))
         ((blocked-exec-head? (car args))
          (analysis-error "unsupported shell in find -exec")
         ) ;
         (else (list (cons 'command (car args)) (cons 'args (cdr args))))
        ) ;cond
      ) ;let
    ) ;define

    (define (find-exec-commands parsed placeholder)
      (map
        (lambda (entry)
          (let* ((kind (car entry))
                 (dir-action? (or (string=? kind "-execdir") (string=? kind "-okdir")))
                 (cmd (exec-command (cadr entry) placeholder))
                ) ;
            (list (cons 'command (assoc-ref 'command cmd))
              (cons 'args (assoc-ref 'args cmd))
              (cons 'dir-action? dir-action?)
            ) ;list
          ) ;let*
        ) ;lambda
        (assoc-ref 'execs parsed)
      ) ;map
    ) ;define

    (define (find-placeholder parsed resolve)
      (let ((starts (assoc-ref 'starts parsed)))
        (and (eq? (assoc-ref 'link-mode parsed) 'P)
          (= (length starts) 1)
          (string? (car starts))
          (resolve (car starts))
        ) ;and
      ) ;let
    ) ;define

    (define (make-find-deps ctx cp pt mk su dw resolve)
      (list (cons 'command-permissions cp)
        (cons 'permission-targets pt)
        (cons 'make-ctx mk)
        (cons 'ctx ctx)
        (cons 'set-unknown su)
        (cons 'dynamic-word? dw)
        (cons 'resolve resolve)
      ) ;list
    ) ;define

    (define (bash-invocation command sargs dyn? perms targets)
      (list (cons 'tool "bash")
        (cons 'command command)
        (cons 'args sargs)
        (cons 'dynamic-command? #f)
        (cons 'dynamic-args? dyn?)
        (cons 'write-target targets)
      ) ;list
    ) ;define

    (define (find-walk sargs args deps)
      (let* ((ref
               (lambda (k) (let ((e (assq k deps))) (if e (cdr e) #f)))
             ) ;ref
             (cp (ref 'command-permissions))
             (pt (ref 'permission-targets))
             (ctx (ref 'ctx))
             (mk (ref 'make-ctx))
             (su (ref 'set-unknown))
             (dw (ref 'dynamic-word?))
             (resolve (ref 'resolve))
             (parsed (parse-find sargs))
             (ph (find-placeholder parsed resolve))
             (self-perms (cp "find" sargs ctx))
            ) ;
        (cons (bash-invocation "find" sargs (dw args) self-perms (pt self-perms ctx))
          (map
            (lambda (sub)
              (let* ((cmd (cdr (assq 'command sub)))
                     (cargs (cdr (assq 'args sub)))
                     (dir? (cdr (assq 'dir-action? sub)))
                     (ictx (mk ctx))
                    ) ;
                (when dir?
                  (su ictx)
                ) ;when
                (let ((perms (cp cmd cargs ictx)))
                  (bash-invocation cmd
                    cargs
                    (or dir? (not (every string? cargs)))
                    perms
                    (pt perms ictx)
                  ) ;bash-invocation
                ) ;let
              ) ;let*
            ) ;lambda
            (find-exec-commands parsed ph)
          ) ;map
        ) ;cons
      ) ;let*
    ) ;define

  ) ;begin
) ;define-library
