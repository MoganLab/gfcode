(define-library (liii gfsh stem)
  (import (scheme base) (scheme char) (liii string))
  (export sh-stem->bash)
  (begin

    ;; bash 元字符：含任意一个即需引号，否则生成的文本会触发
    ;; glob/命令替换/注释等意外语义（反引号尤其构成注入）。
    (define (needs-quote? str)
      (or (string=? str "")
        (let loop
          ((i 0))
          (if (= i (string-length str))
            #f
            (let ((c (string-ref str i)))
              (if (or (char-whitespace? c)
                    (memv c
                      '(#\" #\' #\$ #\` #\\ #\; #\& #\| #\> #\< #\( #\) #\* #\?
                        #\[ #\] #\{ #\} #\~ #\# #\!)
                    ) ;memv
                  ) ;or
                #t
                (loop (+ i 1))
              ) ;if
            ) ;let
          ) ;if
        ) ;let
      ) ;or
    ) ;define

    ;; 安全引号：双引号包裹并转义内部 \ " $ ` 四字符。
    ;; 只包引号不转义会把 a"; rm x; echo " 生成成额外命令（注入），
    ;; 含 $/` 的内容也会触发意外展开/命令替换。
    (define (quote-bash-string str)
      (let ((escaped
              (string-replace (string-replace (string-replace (string-replace str "\\" "\\\\") "\"" "\\\"")
                                "$"
                                "\\$"
                              ) ;string-replace
                "`"
                "\\`"
              ) ;string-replace
            ) ;escaped
           ) ;
        (string-append "\"" escaped "\"")
      ) ;let
    ) ;define

    (define (format-arg-string arg)
      (cond ((string? arg) (if (needs-quote? arg) (quote-bash-string arg) arg))
            ((pair? arg) (format-arg-node arg))
            (else (error 'value-error "gfsh: 未知参数类型" arg))
      ) ;cond
    ) ;define

    (define (format-arg-node node)
      (let ((op (car node)) (args (cdr node)))
        (case op
         ((sh-ref) (string-append "$" (car args)))
         ((sh-tilde) "~")
         ((sh-concat) (apply string-append (map format-concat-item args)))
         ((sh-cmd) (string-append "$(" (sh-stem->bash (car args)) ")"))
         ((sh-proc-in) (string-append "<( " (sh-stem->bash (car args)) " )"))
         (else (error "unknown arg node" node))
        ) ;case
      ) ;let
    ) ;define

    (define (format-concat-item item)
      (cond ((string? item) item)
            ((pair? item) (format-arg-node item))
            (else (error "unknown concat item" item))
      ) ;cond
    ) ;define

    ;; 重定向目标同样需要安全引号：ls > my file.txt 中 file.txt
    ;; 会变成参数而非文件名的一部分。变量/命令替换等 AST 节点
    ;; （sh-ref/sh-concat/sh-cmd）复用 format-arg-string 走同一格式化路径。
    ;; (quote stdout) 等 quote 节点需先于 pair? 分支判定，否则会被
    ;; format-arg-string 当未知 arg 节点报错。
    (define (format-redirect-target target)
      (cond
       ((and (pair? target) (eq? (car target) 'quote)) (symbol->string (cadr target)))
       ((string? target) (format-arg-string target))
       ((pair? target) (format-arg-string target))
       ((symbol? target) (symbol->string target))
       (else (error 'value-error "gfsh: 未知重定向目标" target))
      ) ;cond
    ) ;define

    ;; 赋值值的安全引号：KEY=VAL 中 VAL 含元字符时只引值部分
    ;; （"KEY=a b" 整串加引号在 bash 中不是赋值）。
    (define (format-assignment str)
      (let ((idx (string-index str #\=)))
        (if idx
          (let ((val (substring str (+ idx 1) (string-length str))))
            (string-append (substring str 0 (+ idx 1))
              (if (needs-quote? val) (quote-bash-string val) val)
            ) ;string-append
          ) ;let
          (format-arg-string str)
        ) ;if
      ) ;let
    ) ;define

    ;; env 前缀赋值按赋值规则引号，命令及参数按普通参数格式化。
    (define (format-env-args args)
      (let loop
        ((rem args) (acc '()))
        (if (null? rem)
          (string-join (reverse acc) " ")
          (let ((x (car rem)))
            (if (and (string? x) (string-index x #\=))
              (loop (cdr rem) (cons (format-assignment x) acc))
              (string-join (append (reverse acc) (map format-arg-string rem)) " ")
            ) ;if
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    ;; heredoc 生成：确保内容以换行结尾（否则结束标记粘连、bash
    ;; 无法终止）；内容含 EOF 行时换用不冲突的 marker。
    (define (format-heredoc cmd-text content)
      (let* ((text
               (if
                 (and (> (string-length content) 0)
                   (char=? (string-ref content (- (string-length content) 1)) #\newline)
                 ) ;and
                 content
                 (string-append content "\n")
               ) ;if
             ) ;text
             (marker
               (let loop
                 ((m "EOF") (n 1))
                 (if (string-contains? text (string-append "\n" m "\n"))
                   (loop (string-append "EOF_" (number->string n)) (+ n 1))
                   (if (string-starts? text (string-append m "\n"))
                     (loop (string-append "EOF_" (number->string n)) (+ n 1))
                     m
                   ) ;if
                 ) ;if
               ) ;let
             ) ;marker
            ) ;
        (string-append cmd-text " <<" marker "\n" text marker)
      ) ;let*
    ) ;define

    (define (format-simple-command cmd-name args)
      (if (null? args)
        cmd-name
        (string-join (cons cmd-name (map format-arg-string args)) " ")
      ) ;if
    ) ;define

    (define (sh-stem->bash node)
      (unless (pair? node)
        (error "invalid stem node" node)
      ) ;unless
      (let ((op (car node)) (args (cdr node)))
        (case op
         ((sh-and) (string-join (map sh-stem->bash args) " && "))
         ((sh-or) (string-join (map sh-stem->bash args) " || "))
         ((sh-seq)
          ;; 成员以 & 结尾时不能再拼 "; "（&; 非法），换行分隔
          (let loop
            ((rem args) (acc ""))
            (if (null? rem)
              acc
              (let ((text (sh-stem->bash (car rem))))
                (loop (cdr rem)
                  (cond ((string=? acc "") text)
                        ((string-ends? acc "&") (string-append acc "\n" text))
                        (else (string-append acc "; " text))
                  ) ;cond
                ) ;loop
              ) ;let
            ) ;if
          ) ;let
         ) ;
         ((sh-pipe) (string-join (map sh-stem->bash args) " | "))
         ((sh-if)
          (let ((c (car args)) (th (cadr args)) (el (caddr args)))
            (if (and (pair? el) (eq? (car el) 'noop))
              (string-append "if " (sh-stem->bash c) "; then " (sh-stem->bash th) "; fi")
              (string-append "if "
                (sh-stem->bash c)
                "; then "
                (sh-stem->bash th)
                "; else "
                (sh-stem->bash el)
                "; fi"
              ) ;string-append
            ) ;if
          ) ;let
         ) ;
         ((sh-not) (string-append "! " (sh-stem->bash (car args))))
         ((noop) "")
         ((sh-bg)
          ;; 复合操作数必须包 ( ... ) &：true; true & 在 bash 中
          ;; 只后台化最后一条，语义与 (sh-bg (sh-seq ...)) 不符
          (let ((inner (car args)))
            (if (and (pair? inner) (memq (car inner) '(sh-seq sh-and sh-or
                                                        sh-pipe sh-bg)))
              (string-append "( " (sh-stem->bash inner) " ) &")
              (string-append (sh-stem->bash inner) " &")
            ) ;if
          ) ;let
         ) ;
         ((sh-out)
          (string-append (sh-stem->bash (cadr args))
            " > "
            (format-redirect-target (car args))
          ) ;string-append
         ) ;
         ((sh-append)
          (string-append (sh-stem->bash (cadr args))
            " >> "
            (format-redirect-target (car args))
          ) ;string-append
         ) ;
         ((sh-err)
          (let ((target (car args)) (cmd (cadr args)))
            (if (or (eq? target 'stdout) (equal? target ''stdout))
              (string-append (sh-stem->bash cmd) " 2>&1")
              (string-append (sh-stem->bash cmd) " 2> " (format-redirect-target target))
            ) ;if
          ) ;let
         ) ;
         ((sh-in)
          (let ((target (car args)) (cmd (cadr args)))
            (if (and (pair? target) (eq? (car target) 'sh-heredoc))
              (format-heredoc (sh-stem->bash cmd) (cadr target))
              (string-append (sh-stem->bash cmd) " < " (format-redirect-target target))
            ) ;if
          ) ;let
         ) ;
         ((sh-set)
          (string-append "export "
            (format-assignment (string-append (car args) "=" (cadr args)))
          ) ;string-append
         ) ;
         ((sh-for)
          (let ((var (car args)) (list-node (cadr args)) (body (caddr args)))
            (string-append "for "
              var
              " in "
              (sh-stem->bash list-node)
              "; do "
              (sh-stem->bash body)
              "; done"
            ) ;string-append
          ) ;let
         ) ;
         ((sh-while)
          (let ((cond-ast (car args)) (body (cadr args)))
            (string-append "while "
              (sh-stem->bash cond-ast)
              "; do "
              (sh-stem->bash body)
              "; done"
            ) ;string-append
          ) ;let
         ) ;
         ((sh-list) (string-join (map format-arg-string args) " "))
         ((gfsh) (string-append "( " (string-join (map sh-stem->bash args) "; ") " )"))
         ((sh-group)
          (string-append "{ " (string-join (map sh-stem->bash args) "; ") "; }")
         ) ;
         ((gf) (format-simple-command "gf" args))
         ((env) (format-env-args args))
         (else (format-simple-command (symbol->string op) args))
        ) ;case
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
