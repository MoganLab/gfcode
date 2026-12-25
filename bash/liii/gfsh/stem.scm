(define-library (liii gfsh stem)
  (import (scheme base)
    (scheme char)
    (liii string)
    (liii gfsh path)
    (liii gfsh glob)
  ) ;import
  (export sh-stem->bash)
  (begin

    ;; bash 元字符：含任意一个即需引号，否则生成的文本会触发
    ;; glob/命令替换/注释等意外语义（反引号尤其构成注入）。
    (define (var-char? c)
      (or (char-alphabetic? c) (char-numeric? c) (char=? c #\_))
    ) ;define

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
                        #\[ #\] #\{ #\} #\~ #\#)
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
            ((sh-path? arg) (format-arg-string (sh-path-value arg)))
            ((sh-glob? arg) (format-glob-pattern (sh-glob-pattern arg)))
            ((pair? arg) (format-arg-node arg))
            (else (error 'value-error "gfsh: 未知参数类型" arg))
      ) ;cond
    ) ;define

    (define (escape-glob-literal str)
      (let loop
        ((i 0) (acc '()))
        (if (= i (string-length str))
          (apply string-append (reverse acc))
          (let ((c (string-ref str i)))
            (loop (+ i 1)
              (cons (if (memv c '(#\* #\? #\[ #\])) (string-append "\\" (string c)) (string c))
                acc
              ) ;cons
            ) ;loop
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    ;; 拼接片段里的字面串必须逐字符转义 Shell 控制字符（不能用双引号包裹：
    ;; 引号边界会丢失，往返时 \$A-$B 的片段边界不可恢复，issue #242）。
    ;; 字面 glob 元字符在 format-concat-literal 中另行转义。
    (define (escape-concat-literal str)
      (let loop
        ((i 0) (acc '()))
        (if (= i (string-length str))
          (apply string-append (reverse acc))
          (let ((c (string-ref str i)))
            (loop (+ i 1)
              (cons
                (if (or (char-whitespace? c)
                      (memv c '(#\" #\' #\$ #\` #\\ #\; #\& #\| #\> #\< #\( #\)
                                #\# #\~))
                    ) ;or
                  (string-append "\\" (string c))
                  (string c)
                ) ;if
                acc
              ) ;cons
            ) ;loop
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    (define (format-glob-pattern pattern)
      (escape-concat-literal pattern)
    ) ;define

    (define (format-concat-literal str)
      (escape-glob-literal (escape-concat-literal str))
    ) ;define

    (define (needs-brace? name)
      (and (pair? name) (string=? (string (string-ref name 0)) "?"))
    ) ;define

    (define (format-sh-ref name . ctx)
      (let* ((prev (and (pair? ctx) (car ctx)))
             (next (and (pair? ctx) (pair? (cdr ctx)) (cadr ctx)))
             (brace?
               (or (needs-brace? name)
                 (and (string? prev)
                   (> (string-length prev) 0)
                   (var-char? (string-ref prev (- (string-length prev) 1)))
                 ) ;and
                 (and (string? next)
                   (> (string-length next) 0)
                   (or (var-char? (string-ref next 0)) (char=? (string-ref next 0) #\())
                 ) ;and
               ) ;or
             ) ;brace?
            ) ;
        (string-append "$" (if brace? "{" "") name (if brace? "}" ""))
      ) ;let*
    ) ;define

    (define (format-arg-node node . ctx)
      (let ((op (car node)) (args (cdr node)))
        (case op
         ((sh-ref) (apply format-sh-ref (cons (car args) ctx)))
         ((sh-tilde) "~")
         ((sh-concat)
          (if (and (pair? args)
                (null? (cdr args))
                (pair? (car args))
                (eq? (caar args) 'sh-cmd)
              ) ;and
            (string-append "\"" (format-arg-node (car args)) "\"")
            (let loop
              ((rem args) (acc '()) (prev #f))
              (if (null? rem)
                (apply string-append (reverse acc))
                (let* ((item (car rem))
                       (rest (cdr rem))
                       (next (and (pair? rest) (car rest)))
                       (suffix (if (sh-glob? next) (sh-glob-pattern next) next))
                       (part (cond ((string? item) (format-concat-literal item))
                                   ((pair? item) (format-arg-node item prev suffix))
                                   (else (error 'value-error "gfsh: 未知拼接片段" item))
                             ) ;cond
                       ) ;part
                      ) ;
                  (loop rest (cons part acc) (if (string? item) item prev))
                ) ;let*
              ) ;if
            ) ;let
          ) ;if
         ) ;
         ((sh-cmd)
          (let ((cmd (car args)))
            (string-append "$("
              (sh-stem->bash cmd)
              (if (and (pair? cmd)
                    (eq? (car cmd) 'sh-in)
                    (pair? (cadr cmd))
                    (eq? (caadr cmd) 'sh-heredoc)
                  ) ;and
                "\n)"
                ")"
              ) ;if
            ) ;string-append
          ) ;let
         ) ;
         ((sh-proc-in) (string-append "<( " (sh-stem->bash (car args)) " )"))
         ((sh-path) (format-arg-string (car args)))
         ((sh-glob) (format-glob-pattern (car args)))
         (else (error 'value-error "gfsh: 未知参数节点" node))
        ) ;case
      ) ;let
    ) ;define

    (define (format-concat-item item)
      (cond ((string? item) (escape-concat-literal item))
            ((pair? item) (format-arg-node item))
            (else (error 'value-error "gfsh: 未知拼接片段" item))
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
    (define (quote-assignment-value val)
      (if (needs-quote? val) (quote-bash-string val) val)
    ) ;define

    ;; 节点值已经 format-arg-string 安全引号化（sh-ref 等展开节点
    ;; 保持裸形式），不得再套一层引号。
    (define (format-assignment-val-node val)
      (if (string? val) (quote-assignment-value val) (format-arg-string val))
    ) ;define

    (define (format-assignment str)
      (let ((idx (string-index str #\=)))
        (if idx
          (string-append (substring str 0 (+ idx 1))
            (quote-assignment-value (substring str (+ idx 1) (string-length str)))
          ) ;string-append
          (format-arg-string str)
        ) ;if
      ) ;let
    ) ;define

    ;; env 前缀赋值的值可能是展开节点（(sh-concat "FOO=" (sh-ref ...))），
    ;; 值部分按参数节点格式化后再按赋值规则引号（issue #242）。
    (define (format-env-assign-node node)
      (string-append (cadr node) "=" (format-assignment-val-node (caddr node)))
    ) ;define

    (define (env-assign-node? x)
      (and (pair? x)
        (eq? (car x) 'sh-concat)
        (= (length x) 3)
        (string? (cadr x))
        (let ((s (cadr x)))
          (and (> (string-length s) 1)
            (char=? (string-ref s (- (string-length s) 1)) #\=)
          ) ;and
        ) ;let
      ) ;and
    ) ;define

    ;; env 前缀赋值按赋值规则引号，命令及参数按普通参数格式化。
    (define (format-env-args args)
      (let loop
        ((rem args) (acc '()))
        (if (null? rem)
          (string-join (reverse acc) " ")
          (let ((x (car rem)))
            (cond
             ((and (string? x) (string-index x #\=))
              (loop (cdr rem) (cons (format-assignment x) acc))
             ) ;
             ((env-assign-node? x) (loop (cdr rem) (cons (format-env-assign-node x) acc)))
             (else (string-join (append (reverse acc) (map format-arg-string rem)) " "))
            ) ;cond
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    ;; heredoc 生成：确保内容以换行结尾（否则结束标记粘连、bash
    ;; 无法终止）；内容含 EOF 行时换用不冲突的 marker。
    (define (heredoc-text node)
      (cond
       ((string? node)
        (string-replace (string-replace (string-replace node "\\" "\\\\") "$" "\\$")
          "`"
          "\\`"
        ) ;string-replace
       ) ;
       ((eq? (car node) 'sh-concat)
        (apply string-append (map heredoc-text (cdr node)))
       ) ;
       (else (format-arg-node node))
      ) ;cond
    ) ;define

    (define (format-heredoc cmd-text body)
      (let* ((content (if (string? body) body (heredoc-text body)))
             (text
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
        (string-append cmd-text
          " <<"
          (if (and (string? body)
                (or (string-contains? body "$") (string-contains? body "`"))
              ) ;and
            (string-append "'" marker "'")
            marker
          ) ;if
          "\n"
          text
          marker
        ) ;string-append
      ) ;let*
    ) ;define

    (define (format-simple-command cmd-name args)
      (if (null? args)
        cmd-name
        (string-join (cons cmd-name (map format-arg-string args)) " ")
      ) ;if
    ) ;define

    ;; 模式文本：动态部分（sh-ref/sh-cmd 等）按普通参数展开；
    ;; 字面部分保留 glob 元字符，仅引号空白与引号/反斜杠，
    ;; 避免分词破坏模式又不抑制 glob 语义。
    (define (quote-pattern-literal str)
      (let ((escaped
              (string-replace (string-replace (string-replace (string-replace str "\\" "\\\\") "\"" "\\\"")
                                "'"
                                "\\'"
                              ) ;string-replace
                " "
                "\\ "
              ) ;string-replace
            ) ;escaped
           ) ;
        (string-replace escaped "\t" "\\\t")
      ) ;let
    ) ;define

    (define (format-case-pattern-item item)
      (cond ((string? item) (quote-pattern-literal item))
            ((pair? item) (format-arg-node item))
            (else (error 'value-error "gfsh: 未知 case 模式片段" item))
      ) ;cond
    ) ;define

    (define (format-case-pattern pat)
      (cond ((string? pat) (quote-pattern-literal pat))
            ((and (pair? pat) (eq? (car pat) 'sh-concat))
             (apply string-append (map format-case-pattern-item (cdr pat)))
            ) ;
            ((pair? pat) (format-arg-node pat))
            (else (error 'value-error "gfsh: 未知 case 模式" pat))
      ) ;cond
    ) ;define

    ;; case 分支还原：多模式用 | 连接；空分支体还原为 :（bash 要求
    ;; 分支至少有一条命令，noop 直接省略会生成非法语法）。
    (define (format-case-clause clause)
      (let ((pats (car clause)) (body (cadr clause)))
        (string-append (string-join (map format-case-pattern (cdr pats)) " | ")
          ") "
          (if (and (pair? body) (eq? (car body) 'noop)) ":" (sh-stem->bash body))
          " ;;"
        ) ;string-append
      ) ;let
    ) ;define

    (define (sh-stem->bash node)
      (unless (pair? node)
        (error 'value-error "gfsh: 无效 stem 节点" node)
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
          ;; 值允许是字符串或展开节点（issue #242：FOO=$BAR 存 sh-ref，
          ;; FOO=\$x 存字面 "$x"），统一经 format-arg-string 安全格式化。
          (string-append "export "
            (car args)
            "="
            (format-assignment-val-node (cadr args))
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
         ((sh-case)
          ;; (sh-case word ((sh-list pat ...) body) ...)：模式不经安全
          ;; 引号（否则 *、[Yy] 等 glob 元字符被引号抑制后退化为字面
          ;; 匹配，改变 bash 语义），交 format-case-pattern 处理。
          (string-append "case "
            (format-arg-string (car args))
            " in "
            (string-join (map format-case-clause (cdr args)) " ")
            " esac"
          ) ;string-append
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
