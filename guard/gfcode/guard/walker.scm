;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode guard walker)
  (import (scheme base) (scheme char) (liii error) (liii list) (srfi srfi-13))
  (export sh-guard-walk)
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

    (define (walk-word word)
      (cond ((or (string? word) (symbol? word)) '())
            ((pair? word)
             (case (car word)
                   ((sh-ref sh-tilde) '())
                   ((sh-cmd)
                    (unless (= (length word) 2)
                      (analysis-error "invalid sh-cmd node")
                    ) ;unless
                    (walk-node (cadr word))
                   ) ;
                   ;; 进程替换 <(...) 内部是完整命令，需递归安全分析；
                   ;; 其展开值是 /dev/fd/NN 这类动态路径，归为动态词。
                   ((sh-proc-in)
                    (unless (= (length word) 2)
                      (analysis-error "invalid sh-proc-in node")
                    ) ;unless
                    (walk-node (cadr word))
                   ) ;
                   ((sh-concat) (append-map walk-word (cdr word)))
                   (else (analysis-error "invalid dynamic word"))
             ) ;case
            ) ;
            (else (analysis-error "invalid command word"))
      ) ;cond
    ) ;define

    ;; 命令头波浪号展开（~/bin/tool、~）：~ 只展开为当前用户 home 目录，
    ;; 不执行命令、不依赖会话变量。取词面路径（~ 原样保留）作为命令名，
    ;; 策略按 basename 匹配（sh-guard-canonical-command）仍精确生效，
    ;; 避免对 ~/... 形式的命令整体 fail-closed。其余动态头（$VAR、$(...)）
    ;; 无法静态得知命令身份，仍拒绝分析。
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

    (define (dynamic-word? word)
      (cond ((or (string? word) (symbol? word)) #f)
            ((memq (car word) '(sh-ref sh-tilde sh-cmd sh-proc-in)) #t)
            ((eq? (car word) 'sh-concat) (any dynamic-word? (cdr word)))
            (else #t)
      ) ;cond
    ) ;define

    (define (static-word word)
      (if (or (string? word) (symbol? word))
        (if (symbol? word) (symbol->string word) word)
        (begin
          (walk-word word)
          #f
        ) ;begin
      ) ;if
    ) ;define

    (define (make-invocation head args)
      (let ((command (or (static-word head) (tilde-command-name head))))
        (unless (and command (not (string-prefix? "$" command)))
          (analysis-error "dynamic command name cannot be analyzed safely")
        ) ;unless
        (let ((nested (append-map walk-word args)))
          (cons (list (cons 'tool "bash")
                  (cons 'command command)
                  (cons 'args (map static-word args))
                  (cons 'dynamic-command? #f)
                  (cons 'dynamic-args? (any dynamic-word? args))
                  (cons 'write-target #f)
                ) ;list
            nested
          ) ;cons
        ) ;let
      ) ;let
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
              ;; 终止性选项：env 打印版本/帮助后直接退出，不执行子命令，
              ;; 因此对 guard 无副作用，返回空调用列表即可。只认 --version/--help
              ;; 这两种跨实现（GNU/uutils）通用的长形式，短形式 -V/-h 跨实现不一致。
              ((member (car rest) '("--version" "--help")) '())
              ((and (string? (car rest)) (string=? (car rest) "--")) (cdr rest))
              ((member (car rest) '("-i" "--ignore-environment")) (loop (cdr rest)))
              ((member (car rest) '("-u" "--unset"))
               (if (pair? (cdr rest))
                 (loop (cddr rest))
                 (analysis-error "env -u requires a name")
               ) ;if
              ) ;
              ((and (string? (car rest)) (string-prefix? "--unset=" (car rest)))
               (loop (cdr rest))
              ) ;
              ((and (string? (car rest)) (string-prefix? "-" (car rest)))
               (analysis-error "unsupported env option")
              ) ;
              (else rest)
        ) ;cond
      ) ;let
    ) ;define

    (define (walk-simple ast)
      (let ((words (if (eq? (car ast) 'env) (env-command-args (cdr ast)) ast)))
        (if (null? words) '() (make-invocation (car words) (cdr words)))
      ) ;let
    ) ;define

    (define (walk-words words)
      (append-map walk-word words)
    ) ;define

    (define (walk-body-nodes nodes)
      (append-map walk-node nodes)
    ) ;define

    (define (walk-unary nodes)
      (unless (= (length nodes) 1)
        (analysis-error "invalid unary sh-stem node")
      ) ;unless
      (walk-node (car nodes))
    ) ;define

    (define (redirect-target-stdout? target)
      (or (eq? target 'stdout) (equal? target ''stdout))
    ) ;define

    (define (walk-redirect nodes)
      (unless (= (length nodes) 2)
        (analysis-error "invalid redirect sh-stem node")
      ) ;unless
      (let ((target-calls
              (if
                (or (redirect-target-stdout? (car nodes))
                  (and (pair? (car nodes)) (eq? (caar nodes) 'sh-heredoc))
                ) ;or
                '()
                (walk-word (car nodes))
              ) ;if
            ) ;target-calls
           ) ;
        (append target-calls (walk-node (cadr nodes)))
      ) ;let
    ) ;define

    (define (walk-for nodes)
      (unless (and (= (length nodes) 3) (string? (car nodes)))
        (analysis-error "invalid sh-for node")
      ) ;unless
      (let ((words (cadr nodes)))
        (unless (and (pair? words) (eq? (car words) 'sh-list))
          (analysis-error "invalid sh-for word list")
        ) ;unless
        (append (walk-words (cdr words)) (walk-node (caddr nodes)))
      ) ;let
    ) ;define

    ;; (sh-case word ((sh-list pat ...) body) ...)：逐分支检查模式中的
    ;; 动态词（如 $(...) 命令替换）与分支体命令；执行层不支持 case
    ;; 是 gfsh 的职责，guard 仍需静态分析其中的命令。
    (define (walk-case nodes)
      (when (null? nodes)
        (analysis-error "invalid sh-case node")
      ) ;when
      (append (walk-word (car nodes)) (append-map walk-case-clause (cdr nodes)))
    ) ;define

    (define (walk-case-clause clause)
      (unless (and (pair? clause)
                (= (length clause) 2)
                (pair? (car clause))
                (eq? (caar clause) 'sh-list)
              ) ;and
        (analysis-error "invalid sh-case clause")
      ) ;unless
      (append (walk-words (cdar clause)) (walk-node (cadr clause)))
    ) ;define

    (define (walk-set nodes)
      (unless (and (= (length nodes) 2) (string? (car nodes)))
        (analysis-error "invalid sh-set node")
      ) ;unless
      (walk-word (cadr nodes))
    ) ;define

    (define (walk-node ast)
      (require-node ast)
      ;; 命令头是展开节点（(sh-concat (sh-tilde) ...) 等）：case 的
      ;; datum 匹配对 list key 会按成员语义误入 sh-tilde 等 word 分支，
      ;; 先按 pair 分流交给 walk-simple 做命令名分析。
      (if (pair? (car ast)) (walk-simple ast) (walk-node-symbol ast))
    ) ;define

    (define (walk-node-symbol ast)
      (case (car ast)
            ((noop) '())
            ((sh-and sh-or sh-seq sh-pipe gfsh sh-group) (walk-body-nodes (cdr ast)))
            ((sh-not sh-bg) (walk-unary (cdr ast)))
            ((sh-if)
             (unless (= (length (cdr ast)) 3)
               (analysis-error "invalid sh-if node")
             ) ;unless
             (walk-body-nodes (cdr ast))
            ) ;
            ((sh-while)
             (unless (= (length (cdr ast)) 2)
               (analysis-error "invalid sh-while node")
             ) ;unless
             (walk-body-nodes (cdr ast))
            ) ;
            ((sh-case) (walk-case (cdr ast)))
            ((sh-out sh-append sh-err sh-in) (walk-redirect (cdr ast)))
            ((sh-for) (walk-for (cdr ast)))
            ((sh-set) (walk-set (cdr ast)))
            ((sh-cmd sh-ref sh-tilde sh-concat sh-list sh-heredoc)
             (analysis-error "word node used as a command")
            ) ;
            (else (walk-simple ast))
      ) ;case
    ) ;define

    (define (sh-guard-walk ast)
      (walk-node ast)
    ) ;define

  ) ;begin
) ;define-library
