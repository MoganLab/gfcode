;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi code cli args)
  (import (scheme base)
    (scheme process-context)
    (liii string)
    (liii list)
    (liii path)
    (liii pi code cli args files)
    (liii pi code cli args query)
    (liii pi code core extensions types)
    (liii pi code core extensions registry)
    (liii pi code core extensions discovery)
    (liii pi code core extensions loader)
  ) ;import
  (export parse-pi-args pi-args-ref pi-resolve-timeout format-file-block
    process-file-arguments pi-validate-review-flags pi-normalize-session-name
    pi-cli-args? pi-apply-unknown-flags!
  ) ;export
  (begin

    (define *extensions-loaded* #f)

    ;; 统一扩展加载入口：经 pi-discover-extensions 做层级仲裁
    ;; （内置 → ~/.gf/gfcode → 项目级 .gf/gfcode），同名只加载胜出副本。
    ;; 若先加载内置、再补加载用户级同名副本，listeners / prompt-injectors /
    ;; validators / augmenters 等 append 型注册会重复挂载（事件双发、注入双份），
    ;; 故内置与用户级必须一次性按仲裁结果加载，不能分两批。
    (define (ensure-extensions-loaded! reg)
      (unless *extensions-loaded*
        (set! *extensions-loaded* #t)
        (pi-load-extensions (pi-discover-extensions) reg)
      ) ;unless
      reg
    ) ;define

    (add-registry-initializer! ensure-extensions-loaded!)

    (define (parse-positionals rest file-args messages)
      (if (null? rest)
        (values (reverse file-args) (reverse messages))
        (let ((arg (car rest)))
          (if (string-starts? arg "@")
            (parse-positionals (cdr rest)
              (cons (substring arg 1 (string-length arg)) file-args)
              messages
            ) ;parse-positionals
            (parse-positionals (cdr rest) file-args (cons arg messages))
          ) ;if
        ) ;let
      ) ;if
    ) ;define

    (define (pi-normalize-session-name name)
      (if (not (string? name))
        #f
        (let ((normalized
                (string-join
                  (string-tokenize name
                    (lambda (ch) (or (char=? ch #\return) (char=? ch #\newline)))
                  ) ;string-tokenize
                  " "
                ) ;string-join
              ) ;normalized
             ) ;
          (let ((trimmed (string-trim-both normalized)))
            (if (string-null? trimmed) #f trimmed)
          ) ;let
        ) ;let
      ) ;if
    ) ;define

    (define (%match-prefix-flag arg prefix)
      (let ((full-prefix (string-append prefix "=")))
        (if (string-starts? arg full-prefix)
          (substring arg (string-length full-prefix) (string-length arg))
          #f
        ) ;if
      ) ;let
    ) ;define

    (define (handle-flag-or-opt arg next-arg)
      (cond ((or (string=? arg "-h") (string=? arg "--help")) (values 'help #t 1))
            ((or (string=? arg "-p") (string=? arg "--print")) (values 'print #t 1))
            ((or (string=? arg "-c") (string=? arg "--continue")) (values 'continue #t 1))
            ((or (string=? arg "-r") (string=? arg "--resume")) (values 'resume #t 1))
            ((string=? arg "--compact") (values 'compact #t 1))
            ((string=? arg "--no-auto-compact") (values 'no-auto-compact #t 1))
            ((string=? arg "--no-session") (values 'no-session #t 1))
            ((string=? arg "--no-prompt-history") (values 'no-prompt-history #t 1))
            ((or (string=? arg "--name") (string=? arg "-n"))
             (if next-arg
               (let ((name (pi-normalize-session-name next-arg)))
                 (if name
                   (values 'name name 2)
                   (error 'pi-arg-error "--name requires a non-empty value")
                 ) ;if
               ) ;let
               (error 'pi-arg-error "--name requires a non-empty value")
             ) ;if
            ) ;
            ((or (string=? arg "--no-tools") (string=? arg "--no-builtin-tools"))
             (values 'no-tools #t 1)
            ) ;
            ((string=? arg "--list-models")
             (if (and next-arg
                   (not (string-starts? next-arg "-"))
                   (not (string-starts? next-arg "@"))
                 ) ;and
               (values 'list-models next-arg 2)
               (values 'list-models #t 1)
             ) ;if
            ) ;
            ((and (string=? arg "--mode") next-arg) (values 'mode next-arg 2))
            ((and (string=? arg "--model") next-arg) (values 'model next-arg 2))
            ((and (string=? arg "--provider") next-arg) (values 'provider next-arg 2))
            ((and (string=? arg "--thinking") next-arg)
             (if (member next-arg '("off" "minimal" "low" "medium" "high"
                                    "xhigh" "max"))
               (values 'thinking-level next-arg 2)
               (error 'pi-arg-error
                 (string-append "Invalid thinking level: \""
                   next-arg
                   "\". Allowed values: off, minimal, low, medium, high, xhigh, max"
                 ) ;string-append
               ) ;error
             ) ;if
            ) ;
            ((and (string=? arg "--proxy") next-arg) (values 'proxy next-arg 2))
            ((and (string=? arg "--tools") next-arg) (values 'tools next-arg 2))
            ((and (string=? arg "--exclude-tools") next-arg)
             (values 'exclude-tools next-arg 2)
            ) ;
            ((and (string=? arg "--max-turns") next-arg)
             (values 'max-turns (string->number next-arg) 2)
            ) ;
            ((and (string=? arg "--timeout") next-arg)
             (values 'timeout (string->number next-arg) 2)
            ) ;
            ((and (string=? arg "--session-timeout") next-arg)
             (values 'session-timeout (string->number next-arg) 2)
            ) ;
            ((and (string=? arg "--session-dir") next-arg) (values 'session-dir next-arg 2))
            ((and (string=? arg "--system-prompt") next-arg)
             (values 'system-prompt next-arg 2)
            ) ;
            ((and (string=? arg "--append-system-prompt") next-arg)
             (values 'append-system-prompt next-arg 2)
            ) ;
            ((or (string=? arg "--skill") (string=? arg "--skills"))
             (if next-arg
               (values 'skill-paths next-arg 2)
               (error 'pi-arg-error (string-append arg " requires a path value"))
             ) ;if
            ) ;
            ((or (string=? arg "-w") (string=? arg "--add-dir"))
             (if next-arg
               (values 'add-dirs next-arg 2)
               (error 'pi-arg-error (string-append arg " requires a directory value"))
             ) ;if
            ) ;
            ((string=? arg "--no-skills") (values 'no-skills #t 1))
            ((string=? arg "--no-guard") (values 'no-guard #t 1))
            ((string=? arg "--bash") (values 'gfsh #f 1))
            (else (values #f #f 0))
      ) ;cond
    ) ;define

    ;; 未知 - 开头参数捕获：后随非 - / 非 @ token 视作取值并消费，
    ;; 否则 value 记 #t；返回 (next-args . updated-res)。
    (define (%capture-unknown-flag args arg cur-unknown res)
      (let ((takes-next?
              (and (pair? (cdr args))
                (let ((nxt (cadr args)))
                  (and (not (string-starts? nxt "-")) (not (string-starts? nxt "@")))
                ) ;let
                (not (string=? arg "--"))
              ) ;and
            ) ;takes-next?
           ) ;

        (if takes-next?
          (values (cddr args)
            (pi-args-set res
              'unknown-flags
              (append cur-unknown (list (cons arg (cadr args))))
            ) ;pi-args-set
          ) ;values
          (values (cdr args)
            (pi-args-set res 'unknown-flags (append cur-unknown (list (cons arg #t))))
          ) ;values
        ) ;if
      ) ;let
    ) ;define

    (define (apply-flag-or-opt args res)
      (let* ((arg (car args)) (next (if (pair? (cdr args)) (cadr args) #f)))
        (let-values (((key val consumed) (handle-flag-or-opt arg next)))
          (cond
           ((eq? key 'append-system-prompt)
            (let ((cur (pi-args-ref res 'append-system-prompt '())))
              (values (cddr args)
                (pi-args-set res 'append-system-prompt (append cur (list val)))
              ) ;values
            ) ;let
           ) ;
           ((eq? key 'skill-paths)
            (let ((cur (pi-args-ref res 'skill-paths '())))
              (values (cddr args) (pi-args-set res 'skill-paths (append cur (list val))))
            ) ;let
           ) ;
           ((eq? key 'add-dirs)
            (let ((cur (pi-args-ref res 'add-dirs '())))
              (values (cddr args) (pi-args-set res 'add-dirs (append cur (list val))))
            ) ;let
           ) ;
           ((and key (= consumed 1)) (values (cdr args) (pi-args-set res key val)))
           ((and key (= consumed 2)) (values (cddr args) (pi-args-set res key val)))
           (else
             (let ((cur-unknown (pi-args-ref res 'unknown-flags '())))
               (%capture-unknown-flag args arg cur-unknown res)
             ) ;let
           ) ;else
          ) ;cond
        ) ;let-values
      ) ;let*
    ) ;define

    ;; 覆盖式更新 ext alist：移除同 key 旧项后前置新 (key . val)。
    (define (%ext-set ext key val)
      (cons (cons key val) (filter (lambda (p) (not (eq? (car p) key))) ext))
    ) ;define

    ;; 回填 unknown-flags：扩展加载后，把 parse-pi-args 透传的 (flag . value)
    ;; 对按 registry 的 flag 定义解析为 extensions 键值，并合并扩展默认值。
    ;; unknown-flags 元素为 (flag-string . value) ，value 为 #t（无取值）或
    ;; 后随 token（取值）；--key=val 形式从 flag 串里就地切出。
    ;; 返回值
    ;; ----
    ;; <pi-cli-args>
    ;; 回填后的解析结果；未匹配任何扩展 flag 的 token 保留在 unknown-flags。
    (define (pi-apply-unknown-flags! parsed reg)
      (let* ((flags (extension-registry-flags reg))
             (ext-defaults
               (map (lambda (f) (cons (extension-flag-def-key f) (extension-flag-def-default f)))
                 flags
               ) ;map
             ) ;ext-defaults
             (unknown (pi-args-ref parsed 'unknown-flags '()))
            ) ;
        (let loop
          ((rest unknown) (ext '()) (leftover '()))
          (if (null? rest)
            ;; 覆盖优先：用户传入的 ext 置前，未覆盖的默认值补后
            (let ((merged
                    (append ext (filter (lambda (d) (not (assq (car d) ext))) ext-defaults))
                  ) ;merged
                 ) ;
              (pi-args-set (pi-args-set parsed 'extensions merged)
                'unknown-flags
                (reverse leftover)
              ) ;pi-args-set
            ) ;let
            (let* ((entry (car rest)) (flag-str (car entry)) (raw-val (cdr entry)))
              (let-values (((key val matched?)
                            (%resolve-unknown-flag reg flag-str (if (eq? raw-val #t) #f raw-val))
                           ) ;
                          ) ;
                (if matched?
                  (loop (cdr rest) (%ext-set ext key val) leftover)
                  (loop (cdr rest) ext (cons entry leftover))
                ) ;if
              ) ;let-values
            ) ;let*
          ) ;if
        ) ;let
      ) ;let*
    ) ;define

    ;; 对单个 flag-def 判定是否匹配 flag-str，命中则返回 (values key val #t)。
    (define (%try-flag-match f flag-str maybe-next)
      (let* ((flag-name (extension-flag-def-flag f))
             (aliases (extension-flag-def-aliases f))
             (key (extension-flag-def-key f))
             (takes-arg? (extension-flag-def-takes-arg? f))
             (handler (extension-flag-def-handler f))
             (matches? (or (string=? flag-str flag-name) (member flag-str aliases)))
            ) ;
        (cond
         ((and matches? (procedure? handler))
          (let-values (((v consumed) (handler flag-str maybe-next)))
            (values key v #t)
          ) ;let-values
         ) ;
         ((and takes-arg? (%match-prefix-flag flag-str flag-name))
          =>
          (lambda (val) (values key val #t))
         ) ;
         ((and takes-arg?
            (find (lambda (x) x)
              (map (lambda (nm) (%match-prefix-flag flag-str nm)) aliases)
            ) ;find
          ) ;and
          =>
          (lambda (val) (values key val #t))
         ) ;
         ((and takes-arg? matches?) (values key (or maybe-next #t) #t))
         (matches? (values key #t #t))
         (else (values #f #f #f))
        ) ;cond
      ) ;let*
    ) ;define

    (define (%resolve-unknown-flag reg flag-str maybe-next)
      (let loop
        ((flags (extension-registry-flags reg)))
        (if (null? flags)
          (values #f #f #f)
          (let-values (((key val matched?) (%try-flag-match (car flags) flag-str maybe-next)))
            (if matched? (values key val #t) (loop (cdr flags)))
          ) ;let-values
        ) ;if
      ) ;let
    ) ;define

    (define (pi-validate-review-flags parsed)
      (let* ((reg (or (current-extension-registry) (default-extension-registry)))
             (_ (ensure-extensions-loaded! reg))
             (validators (extension-registry-validators reg))
            ) ;
        (for-each (lambda (v) (v parsed)) validators)
        #t
      ) ;let*
    ) ;define

    (define (parse-pi-args argv)
      (let loop
        ((args argv) (res (make-pi-cli-args)) (file-args '()) (messages '()))
        (cond
         ((null? args)
          (pi-args-set (pi-args-set res 'file-args (reverse file-args))
            'messages
            (reverse messages)
          ) ;pi-args-set
         ) ;
         ((string=? (car args) "--")
          (let-values (((f-args m-args) (parse-positionals (cdr args) file-args messages)))
            (pi-args-set (pi-args-set res 'file-args f-args) 'messages m-args)
          ) ;let-values
         ) ;
         ((string-starts? (car args) "@")
          (let ((arg (car args)))
            (loop (cdr args)
              res
              (cons (substring arg 1 (string-length arg)) file-args)
              messages
            ) ;loop
          ) ;let
         ) ;
         ((string-starts? (car args) "-")
          (let-values (((next-args next-res) (apply-flag-or-opt args res)))
            (loop next-args next-res file-args messages)
          ) ;let-values
         ) ;
         (else (loop (cdr args) res file-args (cons (car args) messages)))
        ) ;cond
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
