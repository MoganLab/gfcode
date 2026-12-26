;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode guard walker)
  (import (scheme base)
    (scheme char)
    (liii error)
    (liii list)
    (liii os)
    (liii path)
    (liii string)
    (liii gfsh glob)
    (gfcode guard types)
    (gfcode guard walk-ctx)
    (gfcode guard command sed)
    (gfcode guard command cp)
    (gfcode guard command mv)
    (gfcode guard command rm)
    (gfcode guard command git)
    (gfcode guard command find)
    (gfcode guard command touch)
  ) ;import
  (export sh-guard-walk sh-guard-has-glob?)
  (begin

    (define (analysis-error message)
      (error 'sh-guard-analysis-error message)
    ) ;define

    (define (require-node ast)
      (unless
        (and (pair? ast) (or (symbol? (car ast)) (pair? (car ast))))
        (analysis-error "invalid sh-stem node")
      ) ;unless
    ) ;define

    (define (dynamic-word? word)
      (cond ((or (string? word) (symbol? word)) #f)
            ((pair? word)
             (case (car word)
                   ((sh-ref sh-tilde sh-cmd sh-proc-in sh-glob) #t)
                   ((sh-concat) (any dynamic-word? (cdr word)))
                   ((sh-path) #f)
                   (else #t)
             ) ;case
            ) ;
            (else #t)
      ) ;cond
    ) ;define

    (define (walk-word word ctx)
      (cond ((or (string? word) (symbol? word)) '())
            ((pair? word)
             (case (car word)
                   ((sh-ref sh-tilde sh-path sh-glob) '())
                   ((sh-cmd)
                    (unless (= (length word) 2)
                      (analysis-error "invalid sh-cmd node")
                    ) ;unless
                    (let ((snap (ctx-snapshot ctx)))
                      (let ((r (walk-node (cadr word) ctx)))
                        (ctx-restore! ctx snap)
                        r
                      ) ;let
                    ) ;let
                   ) ;
                   ((sh-proc-in)
                    (unless (= (length word) 2)
                      (analysis-error "invalid sh-proc-in node")
                    ) ;unless
                    (let ((snap (ctx-snapshot ctx)))
                      (let ((r (walk-node (cadr word) ctx)))
                        (ctx-restore! ctx snap)
                        r
                      ) ;let
                    ) ;let
                   ) ;
                   ((sh-concat) (append-map (lambda (w) (walk-word w ctx)) (cdr word)))
                   (else (analysis-error "invalid dynamic word"))
             ) ;case
            ) ;
            (else (analysis-error "invalid command word"))
      ) ;cond
    ) ;define

    (define (static-word word ctx)
      (cond ((string? word) word)
            ((symbol? word) (symbol->string word))
            ((and (pair? word) (eq? (car word) 'sh-path)) (cadr word))
            (else (walk-word word ctx) #f)
      ) ;cond
    ) ;define

    (define (word-once word ctx)
      (cond ((string? word) (cons word '()))
            ((symbol? word) (cons (symbol->string word) '()))
            ((and (pair? word) (eq? (car word) 'sh-path)) (cons (cadr word) '()))
            (else (cons #f (walk-word word ctx)))
      ) ;cond
    ) ;define

    (define (invocation-field inv key)
      (let ((e (assq key inv)))
        (if e (cdr e) #f)
      ) ;let
    ) ;define

    (define (set-write-target inv target)
      (let loop
        ((rest inv) (acc '()))
        (cond
         ((null? rest) (reverse (cons (cons 'write-target target) acc)))
         ((eq? (car (car rest)) 'write-target)
          (append (reverse acc) (list (cons 'write-target target)) (cdr rest))
         ) ;
         (else (loop (cdr rest) (cons (car rest) acc)))
        ) ;cond
      ) ;let
    ) ;define

    (define (prepend-write-target inv target)
      (set-write-target inv
        (cons target (or (invocation-field inv 'write-target) '()))
      ) ;set-write-target
    ) ;define

    (define (command-basename name)
      (let* ((text name)
             (back (string-index-right text #\\))
             (fwd (string-index-right text #\/))
             (sep (if (and back fwd) (max back fwd) (or back fwd)))
             (base (if sep (substring text (+ sep 1)) text))
             (lower (string-downcase base))
             (dot (string-index-right lower #\.))
            ) ;
        (if
          (and dot
            (> dot 0)
            (member (substring lower (+ dot 1)) '("exe" "cmd" "bat" "com"))
          ) ;and
          (substring lower 0 dot)
          lower
        ) ;if
      ) ;let*
    ) ;define

    (define (command-permissions command args ctx)
      (let ((cmd (command-basename command)))
        (cond ((string=? cmd "sed") (sed-permissions (parse-sed args)))
              ((string=? cmd "cp") (cp-permissions (parse-cp args)))
              ((string=? cmd "mv") (mv-permissions (parse-mv args)))
              ((string=? cmd "rm") (rm-permissions (parse-rm args)))
              ((string=? cmd "git") (git-permissions (parse-git args) (ctx-cwd ctx)))
              ((string=? cmd "find") (find-permissions (parse-find args)))
              ((string=? cmd "touch") (touch-permissions (parse-touch args)))
              (else '())
        ) ;cond
      ) ;let
    ) ;define

    (define (permission-targets perms ctx)
      (append-map
        (lambda (perm)
          (let ((kind (sh-guard-permission-kind perm))
                (path (sh-guard-permission-path perm))
                (entry? (sh-guard-permission-entry? perm))
               ) ;
            (if (eq? kind 'write)
              (cond ((eq? path 'unknown-write-target) (list unknown-write-target))
                    ((and (string? path) entry?)
                     (let ((resolved (resolve-entry-path-string path ctx)))
                       (if (eq? resolved unknown-write-target)
                         (list unknown-write-target)
                         (list (cons 'entry resolved))
                       ) ;if
                     ) ;let
                    ) ;
                    ((string? path) (list (resolve-path-string path ctx)))
                    (else (list unknown-write-target))
              ) ;cond
              '()
            ) ;if
          ) ;let
        ) ;lambda
        perms
      ) ;append-map
    ) ;define

    (define (find-deps ctx args)
      (list (cons 'command-permissions command-permissions)
        (cons 'permission-targets permission-targets)
        (cons 'make-ctx (lambda (c) (ctx-snapshot c)))
        (cons 'ctx ctx)
        (cons 'set-unknown ctx-set-cwd-unknown!)
        (cons 'dynamic-word? (lambda (a) (any dynamic-word? a)))
        (cons 'resolve
          (lambda (s) (let ((p (resolve-entry-path-string s ctx))) (and (string? p) p)))
        ) ;cons
      ) ;list
    ) ;define

    (define (make-invocation head args ctx)
      (let ((command (or (static-word head ctx) (tilde-command-name head))))
        (unless (and command (not (string-starts? command "$")))
          (analysis-error "dynamic command name cannot be analyzed safely")
        ) ;unless
        (let ((pairs (map (lambda (w) (word-once w ctx)) args)))
          (let ((sargs (map car pairs))
                (nested (apply append (map cdr pairs)))
                (dynamic-args?
                  (any (lambda (p) (not (car p))) pairs)
                ) ;dynamic-args?
               ) ;
            (if (and command (string=? (command-basename command) "find"))
              (append (find-walk sargs args (find-deps ctx args)) nested)
              (let ((perms (if (string? command) (command-permissions command sargs ctx) '())))
                (cons (bash-invocation command
                        sargs
                        dynamic-args?
                        perms
                        (permission-targets perms ctx)
                      ) ;bash-invocation
                  nested
                ) ;cons
              ) ;let
            ) ;if
          ) ;let
        ) ;let
      ) ;let
    ) ;define

    (define (unwrap-command-wrapper wrapper words)
      (if (eq? wrapper 'builtin) words (skip-command-options words))
    ) ;define

    (define (skip-command-options words)
      (cond ((null? words) '())
            ((not (string? (car words))) words)
            ((string=? (car words) "--") (cdr words))
            ((string=? (car words) "-p") (skip-command-options (cdr words)))
            ((or (string=? (car words) "-v") (string=? (car words) "-V")) '())
            ((string-starts? (car words) "-") (analysis-error "unsupported command option"))
            (else words)
      ) ;cond
    ) ;define

    (define (walk-simple ast ctx)
      (let* ((env? (eq? (car ast) 'env))
             (words
               (cond (env? (env-command-args (cdr ast)))
                     ((eq? (car ast) 'command) (unwrap-command-wrapper 'command (cdr ast)))
                     ((eq? (car ast) 'builtin) (unwrap-command-wrapper 'builtin (cdr ast)))
                     (else ast)
               ) ;cond
             ) ;words
            ) ;
        (if (null? words)
          '()
          (let ((invs (make-invocation (car words) (cdr words) ctx)))
            (when
              (and (not env?)
                (pair? invs)
                (string? (invocation-field (car invs) 'command))
                (string=? (invocation-field (car invs) 'command) "cd")
              ) ;and
              (apply-cd! ctx (cdr words))
            ) ;when
            invs
          ) ;let
        ) ;if
      ) ;let*
    ) ;define

    (define (walk-words words ctx)
      (append-map (lambda (w) (walk-word w ctx)) words)
    ) ;define

    (define (walk-body-nodes nodes ctx)
      (append-map (lambda (n) (walk-node n ctx)) nodes)
    ) ;define

    (define (walk-from-snap node base-snap ctx)
      (ctx-restore! ctx base-snap)
      (let ((invs (walk-node node ctx)))
        (cons invs (ctx-snapshot ctx))
      ) ;let
    ) ;define

    (define loop-iteration-bound 3)
    (define (walk-while parts ctx)
      (unless (= (length parts) 2)
        (analysis-error "invalid sh-while node")
      ) ;unless
      (let ((cond-node (car parts)) (body-node (cadr parts)))
        (let loop
          ((cur (ctx-snapshot ctx)) (seen '()) (exit-snaps '()) (invs '()) (n 0))
          (let* ((cond-invs (begin (ctx-restore! ctx cur) (walk-node cond-node ctx)))
                 (cond-snap (ctx-snapshot ctx))
                 (body-invs (walk-node body-node ctx))
                 (after-body (ctx-snapshot ctx))
                 (round-invs (cons (append cond-invs body-invs) invs))
                 (round-exits (cons cond-snap exit-snaps))
                 (converged? (any (lambda (s) (snapshot-equal? s after-body)) (cons cur seen)))
                ) ;
            (cond (converged? (ctx-join-snapshots! ctx round-exits)
                    (apply append (reverse round-invs))
                  ) ;converged?
                  ((>= (+ n 1) loop-iteration-bound)
                   (ctx-set-cwd-unknown! ctx)
                   (ctx-mark-all-vars-unknown! ctx)
                   (append (apply append (reverse round-invs))
                     (list (bash-invocation #f '() #f '() (list unknown-write-target)))
                   ) ;append
                  ) ;
                  (else (loop after-body (cons cur seen) round-exits round-invs (+ n 1)))
            ) ;cond
          ) ;let*
        ) ;let
      ) ;let
    ) ;define

    (define (walk-and-or nodes ctx)
      (let loop
        ((rest nodes) (after-A-snap (ctx-snapshot ctx)) (invs '()) (snaps '()))
        (cond ((null? rest) (ctx-join-snapshots! ctx snaps) (apply append (reverse invs)))
              (else (ctx-restore! ctx after-A-snap)
                (let ((r (walk-node (car rest) ctx)))
                  (let ((after-B-snap (ctx-snapshot ctx)))
                    (loop (cdr rest)
                      after-B-snap
                      (cons r invs)
                      (cons after-A-snap (cons after-B-snap snaps))
                    ) ;loop
                  ) ;let
                ) ;let
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define (walk-redirect op nodes ctx)
      (unless (= (length nodes) 2)
        (analysis-error "invalid redirect sh-stem node")
      ) ;unless
      (let ((target (car nodes)) (inner (cadr nodes)))
        (let ((target-calls
                (cond ((redirect-target-stdout? target) '())
                      ((and (pair? target) (eq? (car target) 'sh-heredoc))
                       (walk-word (cadr target) ctx)
                      ) ;
                      (else (walk-word target ctx))
                ) ;cond
              ) ;target-calls
              (write-target (redirect-write-target op target ctx))
             ) ;
          (let ((inner-invs (walk-node inner ctx)))
            (let ((attached
                    (if write-target
                      (map (lambda (inv) (prepend-write-target inv write-target)) inner-invs)
                      inner-invs
                    ) ;if
                  ) ;attached
                 ) ;
              (append target-calls
                (if (and write-target (null? inner-invs))
                  (list (bash-invocation #f '() #f '() (list write-target)))
                  attached
                ) ;if
              ) ;append
            ) ;let
          ) ;let
        ) ;let
      ) ;let
    ) ;define

    (define (walk-for-body-once body var item-val base-snap ctx)
      (ctx-restore! ctx base-snap)
      (ctx-put-var! ctx var item-val)
      (let ((invs (walk-node body ctx)))
        (cons invs (ctx-snapshot ctx))
      ) ;let
    ) ;define

    (define (walk-for nodes ctx)
      (unless (and (= (length nodes) 3) (string? (car nodes)))
        (analysis-error "invalid sh-for node")
      ) ;unless
      (let ((words (cadr nodes)) (var (car nodes)) (body (caddr nodes)))
        (unless (and (pair? words) (eq? (car words) 'sh-list))
          (analysis-error "invalid sh-for word list")
        ) ;unless
        (let ((word-invs (walk-words (cdr words) ctx)))
          (let ((base (ctx-snapshot ctx)))
            (ctx-restore! ctx base)
            (let ((item-vals (map (lambda (w) (expand-word-to-string w ctx)) (cdr words))))
              (if (null? item-vals)
                (begin
                  (ctx-restore! ctx base)
                  word-invs
                ) ;begin
                (let loop
                  ((rest item-vals) (cur base) (invs (list word-invs)))
                  (if (null? rest)
                    (begin
                      (ctx-restore! ctx cur)
                      (apply append (reverse invs))
                    ) ;begin
                    (let ((result (walk-for-body-once body var (car rest) cur ctx)))
                      (loop (cdr rest) (cdr result) (cons (car result) invs))
                    ) ;let
                  ) ;if
                ) ;let
              ) ;if
            ) ;let
          ) ;let
        ) ;let
      ) ;let
    ) ;define

    (define (walk-case nodes ctx)
      (when (null? nodes)
        (analysis-error "invalid sh-case node")
      ) ;when
      (let ((entry (ctx-snapshot ctx)))
        (let ((word-invs (walk-word (car nodes) ctx)))
          (let ((base (ctx-snapshot ctx)))
            (let loop
              ((clauses (cdr nodes)) (invs-acc (list word-invs)) (snaps (list base)))
              (cond ((null? clauses)
                     (ctx-join-snapshots! ctx snaps)
                     (apply append (reverse invs-acc))
                    ) ;
                    (else
                      (let ((result (walk-case-clause-from-snap (car clauses) base ctx)))
                        (loop (cdr clauses) (cons (car result) invs-acc) (cons (cdr result) snaps))
                      ) ;let
                    ) ;else
              ) ;cond
            ) ;let
          ) ;let
        ) ;let
      ) ;let
    ) ;define

    (define (walk-case-clause-from-snap clause base-snap ctx)
      (unless (and (pair? clause)
                (= (length clause) 2)
                (pair? (car clause))
                (eq? (caar clause) 'sh-list)
              ) ;and
        (analysis-error "invalid sh-case clause")
      ) ;unless
      (ctx-restore! ctx base-snap)
      (let ((invs (append (walk-words (cdar clause) ctx) (walk-node (cadr clause) ctx))))
        (cons invs (ctx-snapshot ctx))
      ) ;let
    ) ;define

    (define (walk-set nodes ctx)
      (unless (and (= (length nodes) 2) (string? (car nodes)))
        (analysis-error "invalid sh-set node")
      ) ;unless
      (let ((calls (walk-word (cadr nodes) ctx)))
        (let ((v (expand-word-to-string (cadr nodes) ctx)))
          (ctx-put-var! ctx (car nodes) v)
        ) ;let
        calls
      ) ;let
    ) ;define

    (define (walk-node ast ctx)
      (require-node ast)
      (if (pair? (car ast)) (walk-simple ast ctx) (walk-node-symbol ast ctx))
    ) ;define

    (define (walk-node-symbol ast ctx)
      (case (car ast)
            ((noop) '())
            ((sh-and sh-or) (walk-and-or (cdr ast) ctx))
            ((sh-seq sh-group) (walk-body-nodes (cdr ast) ctx))
            ((sh-pipe)
             (let ((snap (ctx-snapshot ctx)))
               (let ((r
                       (append-map
                         (lambda (n) (let ((r (walk-node n ctx))) (ctx-restore! ctx snap) r))
                         (cdr ast)
                       ) ;append-map
                     ) ;r
                    ) ;
                 (ctx-restore! ctx snap)
                 r
               ) ;let
             ) ;let
            ) ;
            ((sh-not)
             (unless (= (length (cdr ast)) 1)
               (analysis-error "invalid unary sh-stem node")
             ) ;unless
             (walk-node (car (cdr ast)) ctx)
            ) ;
            ((sh-bg)
             (unless (= (length (cdr ast)) 1)
               (analysis-error "invalid unary sh-stem node")
             ) ;unless
             (let ((snap (ctx-snapshot ctx)))
               (let ((r (walk-node (car (cdr ast)) ctx)))
                 (ctx-restore! ctx snap)
                 r
               ) ;let
             ) ;let
            ) ;
            ((sh-if)
             (unless (= (length (cdr ast)) 3)
               (analysis-error "invalid sh-if node")
             ) ;unless
             (let ((parts (cdr ast)))
               (let ((cond-invs (walk-node (car parts) ctx)))
                 (let ((base (ctx-snapshot ctx)))
                   (let ((then-result (walk-from-snap (cadr parts) base ctx)))
                     (let ((else-result (walk-from-snap (caddr parts) base ctx)))
                       (ctx-join-snapshots! ctx (list (cdr then-result) (cdr else-result)))
                       (append cond-invs (car then-result) (car else-result))
                     ) ;let
                   ) ;let
                 ) ;let
               ) ;let
             ) ;let
            ) ;
            ((sh-while) (walk-while (cdr ast) ctx))
            ((sh-case) (walk-case (cdr ast) ctx))
            ((sh-out sh-append sh-err sh-in) (walk-redirect (car ast) (cdr ast) ctx))
            ((sh-for) (walk-for (cdr ast) ctx))
            ((sh-set) (walk-set (cdr ast) ctx))
            ((gfsh)
             (let ((snap (ctx-snapshot ctx)))
               (let ((r (walk-body-nodes (cdr ast) ctx)))
                 (ctx-restore! ctx snap)
                 r
               ) ;let
             ) ;let
            ) ;
            ((sh-cmd sh-ref sh-tilde sh-concat sh-list sh-heredoc)
             (analysis-error "word node used as a command")
            ) ;
            ((break continue)
             (analysis-error "break/continue not supported in guard analysis")
            ) ;
            (else (walk-simple ast ctx))
      ) ;case
    ) ;define

    (define (expand-write-targets invs)
      (append-map
        (lambda (inv)
          (let ((targets (invocation-field inv 'write-target)))
            (cond
             ((or (not (pair? targets)) (null? targets)) (list (set-write-target inv #f)))
             (else (map (lambda (t) (set-write-target inv t)) targets))
            ) ;cond
          ) ;let
        ) ;lambda
        invs
      ) ;append-map
    ) ;define

    ;; 全树扫描是否含 sh-glob 活动模式节点：与 gfsh 执行层预检一致，
    ;; 让 Guard 在审批阶段即明确拒绝 globbing，而非把它当作静态路径审批。
    (define (sh-guard-has-glob? x)
      (cond ((sh-glob? x) #t)
            ((or (string? x) (symbol? x)) #f)
            ((and (pair? x) (pair? (car x))) (any sh-guard-has-glob? x))
            ((pair? x)
             (let ((op (car x)))
               (case op
                ((sh-ref sh-tilde sh-path) #f)
                ((sh-heredoc) (sh-guard-has-glob? (cadr x)))
                ((sh-glob) #t)
                ((sh-concat sh-list sh-and sh-or sh-seq sh-pipe sh-group gfsh sh-while sh-case)
                 (any sh-guard-has-glob? (cdr x))
                ) ;
                ((sh-cmd sh-proc-in sh-not sh-bg) (sh-guard-has-glob? (cadr x)))
                ((sh-set) (sh-guard-has-glob? (caddr x)))
                ((sh-out sh-append sh-err sh-in)
                 (or (sh-guard-has-glob? (cadr x)) (sh-guard-has-glob? (caddr x)))
                ) ;
                ((sh-if)
                 (or (sh-guard-has-glob? (cadr x))
                   (sh-guard-has-glob? (caddr x))
                   (sh-guard-has-glob? (cadddr x))
                 ) ;or
                ) ;
                ((sh-for) (or (sh-guard-has-glob? (caddr x)) (sh-guard-has-glob? (cadddr x))))
                (else (any sh-guard-has-glob? (cdr x)))
               ) ;case
             ) ;let
            ) ;
            (else #f)
      ) ;cond
    ) ;define

    (define* (sh-guard-walk ast (cwd "."))
      (let ((ctx (make-ctx cwd)))
        (expand-write-targets (walk-node ast ctx))
      ) ;let
    ) ;define*

  ) ;begin
) ;define-library
