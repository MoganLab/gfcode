;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the Apache License, Version 2.0 (the "License");
;; you may not use this file except in compliance with the License.
;; You may obtain a copy of the License at
;;
;; http://www.apache.org/licenses/LICENSE-2.0
;;
;; Unless required by applicable law or agreed to in writing, software
;; distributed under the License is distributed on an "AS IS" BASIS,
;; WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
;; See the License for the specific language governing permissions and limitations
;; under the License.
;;

(define-library (liii gfsh parser)
  (import (scheme base)
    (scheme char)
    (liii string)
    (liii gfsh lexer)
    (liii gfsh escape)
    (liii gfsh path)
    (liii gfsh glob)
  ) ;import
  (export bash->sh-stem)
  (begin

    (define (var-char? c)
      (or (char-alphabetic? c) (char-numeric? c) (char=? c #\_))
    ) ;define

    ;; 定位 $( 的匹配 ')'：start 指向 '(' 后首字符。引号内、转义
    ;; 的括号不参与配对（skip-subshell-span，bash 语义），否则
    ;; grep "define (foo" 这类模式里的 ( 会误增配对深度。
    (define (find-subshell-paren str start len)
      (let ((end-p (skip-subshell-span str (- start 1) len)))
        (if end-p
          (- end-p 1)
          (error 'value-error (string-append "gfsh: unclosed $( in " str))
        ) ;if
      ) ;let
    ) ;define

    (define (default-value-expansion? str start len)
      (and (< (+ start 1) len)
        (char=? (string-ref str start) #\{)
        (let* ((name-start (+ start 1)) (name-end (find-var-end str name-start len)))
          (and (> name-end name-start)
            (< name-end len)
            (let ((p name-end))
              (or (memv (string-ref str p) '(#\- #\+ #\= #\?))
                (and (char=? (string-ref str p) #\:)
                  (< (+ p 2) len)
                  (memv (string-ref str (+ p 1)) '(#\- #\+ #\= #\?))
                ) ;and
              ) ;or
            ) ;let
          ) ;and
        ) ;let*
      ) ;and
    ) ;define

    (define (find-braced-expansion-end str start len)
      (let loop
        ((p start))
        (cond ((>= p len) (error 'value-error "gfsh: unclosed ${...} expansion"))
              ((char=? (string-ref str p) #\}) p)
              (else (loop (+ p 1)))
        ) ;cond
      ) ;let
    ) ;define

    (define (unsupported-default-value-error! str start len)
      (let ((end (find-braced-expansion-end str (+ start 1) len)))
        (error 'value-error
          (string-append "gfsh: unsupported syntax: "
            (substring str (- start 1) (+ end 1))
            " (default-value syntax is not supported)"
          ) ;string-append
        ) ;error
      ) ;let
    ) ;define

    (define (find-var-end str start len)
      (let loop
        ((p start))
        (if (and (< p len) (var-char? (string-ref str p))) (loop (+ p 1)) p)
      ) ;let
    ) ;define

    (define (find-lit-end str start len)
      (let loop
        ((p start))
        (if (or (>= p len)
              (char=? (string-ref str p) #\$)
              ;; 哨兵字符需单独走还原分支，不能被字面段吞掉
              (sentinel-char? (string-ref str p))
            ) ;or
          p
          (loop (+ p 1))
        ) ;if
      ) ;let
    ) ;define

    ;; 哨兵后跟 ( 或 { 时，整个 $(...) / ${...} 文本都是字面量
    ;; （\$(cmd) 不执行子 shell，issue #242），复用跳读函数定位结束。
    (define (escaped-expansion-end str pos len)
      (cond ((>= (+ pos 1) len) (+ pos 1))
            ((char=? (string-ref str (+ pos 1)) #\()
             (+ (find-subshell-paren str (+ pos 2) len) 1)
            ) ;
            ((char=? (string-ref str (+ pos 1)) #\{)
             (+ (find-braced-expansion-end str (+ pos 2) len) 1)
            ) ;
            (else (+ pos 1))
      ) ;cond
    ) ;define

    ;; bash 波浪号展开：仅在词首（pos=0）的 ~ 触发。
    ;; 支持 ~ 与 ~/rest；~user 需 getpwnam 查找，gfsh 不支持，
    ;; 不命中即保留为字面量（与 bash 中该用户不存在时一致）。
    ;; 引号内 ~ 不展开：lexer 的 STRING 走 parse-word-elements 时
    ;; 传 tilde?=#f（与 bash 一致），WORD 传 #t。单引号产 SQUOTE
    ;; 不经此函数，天然不展开。
    (define (tilde-prefix? str pos tilde?)
      (and tilde?
        (= pos 0)
        (char=? (string-ref str pos) #\~)
        (or (= (string-length str) 1) (char=? (string-ref str (+ pos 1)) #\/))
      ) ;and
    ) ;define

    (define (parse-word-elements str tilde?)
      (let ((len (string-length str)))
        (let loop
          ((pos 0) (acc '()))
          (cond ((>= pos len) (reverse acc))
                ((sentinel-char? (string-ref str pos))
                 ;; 转义产生的 $ / ~：还原为字面片段，不触发展开
                 (let ((end-p (if (char=? (string-ref str pos) (string-ref escaped-dollar 0))
                                (escaped-expansion-end str pos len)
                                (+ pos 1)
                              ) ;if
                       ) ;end-p
                      ) ;
                   (loop end-p (cons (restore-literal (substring str pos end-p)) acc))
                 ) ;let
                ) ;
                ((tilde-prefix? str pos tilde?)
                 ;; ~ 展开成节点；~/rest 中的 /rest 仍走后续 lit 段拼接，
                 ;; 多段时由 parse-word-or-string 自然包成 sh-concat。
                 (loop (+ pos 1) (cons (list 'sh-tilde) acc))
                ) ;
                ((and (char=? (string-ref str pos) #\$)
                   (< (+ pos 1) len)
                   (char=? (string-ref str (+ pos 1)) #\()
                 ) ;and
                 (let* ((end-p (find-subshell-paren str (+ pos 2) len))
                        (inner (substring str (+ pos 2) end-p))
                        (cmd-ast (bash->sh-stem inner))
                       ) ;
                   (loop (+ end-p 1) (cons (list 'sh-cmd cmd-ast) acc))
                 ) ;let*
                ) ;
                ((and (char=? (string-ref str pos) #\$)
                   (< (+ pos 1) len)
                   (char=? (string-ref str (+ pos 1)) #\{)
                   (let ((end-p (find-braced-expansion-end str (+ pos 2) len)))
                     (and (> end-p (+ pos 2)) (= (find-var-end str (+ pos 2) end-p) end-p))
                   ) ;let
                 ) ;and
                 (let ((end-p (find-braced-expansion-end str (+ pos 2) len)))
                   (loop (+ end-p 1) (cons (list 'sh-ref (substring str (+ pos 2) end-p)) acc))
                 ) ;let
                ) ;
                ((and (char=? (string-ref str pos) #\$)
                   (default-value-expansion? str (+ pos 1) len)
                 ) ;and
                 (unsupported-default-value-error! str (+ pos 1) len)
                ) ;
                ((and (char=? (string-ref str pos) #\$)
                   (< (+ pos 1) len)
                   (char=? (string-ref str (+ pos 1)) #\?)
                 ) ;and
                 ;; $? 是 bash 特殊参数（上一条命令退出码），单字符名，
                 ;; 不走 find-var-end（? 不是 var-char 会停在 ? 前得到空名）。
                 (loop (+ pos 2) (cons (list 'sh-ref "?") acc))
                ) ;
                ((char=? (string-ref str pos) #\$)
                 (let* ((end-p (find-var-end str (+ pos 1) len))
                        (var-name (substring str (+ pos 1) end-p))
                       ) ;
                   (if (string=? var-name "")
                     (loop (+ pos 1) (cons "$" acc))
                     (loop end-p (cons (list 'sh-ref var-name) acc))
                   ) ;if
                 ) ;let*
                ) ;
                (else
                  (let* ((end-p (find-lit-end str pos len)) (lit (substring str pos end-p)))
                    (loop end-p (cons lit acc))
                  ) ;let*
                ) ;else
          ) ;cond
        ) ;let
      ) ;let
    ) ;define

    (define (token-type tok)
      (if (null? tok) #f (car tok))
    ) ;define

    (define (token-val tok)
      (if (null? tok) #f (cadr tok))
    ) ;define

    ;; WORD/WORD_PARTS 携带的 bare-glob? 标记：裸词中出现未引号/未转义
    ;; 的 glob 元字符时为真，供 parser 包成 (sh-glob ...) 活动模式节点。
    (define (token-bare-glob? tok)
      (and (pair? tok)
        (memq (car tok) '(WORD WORD_PARTS))
        (pair? (cdr tok))
        (pair? (cddr tok))
        (caddr tok)
      ) ;and
    ) ;define

    ;; 相邻字面串合并：转义哨兵还原出的 "$" 与后续 "TMP" 必须合为
    ;; "$TMP"，否则展开层只展开节点、字面串原样保留，$ 会丢失。
    (define (merge-lit-elems elems)
      (let loop
        ((rem elems) (acc '()))
        (cond ((null? rem) (reverse acc))
              ((and (string? (car rem))
                 (pair? acc)
                 (string? (car acc))
                 (not (literal-glob-fragment? (car rem)))
                 (not (literal-glob-fragment? (car acc)))
               ) ;and
               (loop (cdr rem) (cons (string-append (car acc) (car rem)) (cdr acc)))
              ) ;
              (else (loop (cdr rem) (cons (car rem) acc)))
        ) ;cond
      ) ;let
    ) ;define

    ;; 元素列表→单参数节点：空→空串，单元素原样，多元素包 sh-concat。
    ;; 单个字面字符串且具有明显路径形态时包成 sh-path，保留原始路径文本，
    ;; 不做平台替换（仅描述路径形态，用途由命令语义层决定）。
    (define (elems->arg elems)
      (let ((merged (merge-lit-elems elems)))
        (cond ((null? merged) "")
              ((null? (cdr merged))
               (let ((s (car merged)))
                 (if (and (string? s) (not (literal-glob-fragment? s)) (sh-path-like-string? s))
                   (sh-path s)
                   s
                 ) ;if
               ) ;let
              ) ;
              (else (cons 'sh-concat merged))
        ) ;cond
      ) ;let
    ) ;define

    (define (word-parts tok)
      (if (eq? (token-type tok) 'WORD_PARTS) (token-val tok) (list tok))
    ) ;define

    (define (protect-glob-literals str)
      (let loop
        ((i 0) (acc '()))
        (if (= i (string-length str))
          (apply string-append (reverse acc))
          (let ((c (string-ref str i)))
            (loop (+ i 1)
              (cons (if (memv c '(#\* #\? #\[ #\])) (escape-literal c) (string c)) acc)
            ) ;loop
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    (define (part-elements tok tilde?)
      (let ((val (token-val tok)))
        (case (token-type tok)
              ((WORD) (parse-word-elements val tilde?))
              ((STRING)
               (map (lambda (elem) (if (string? elem) (protect-glob-literals elem) elem))
                 (parse-word-elements val #f)
               ) ;map
              ) ;
              ((SQUOTE) (list (protect-glob-literals (restore-literal val))))
              ((BACKTICK) (list (list 'sh-cmd (bash->sh-stem val))))
              ((PROCSUB_IN) (list (list 'sh-proc-in (bash->sh-stem val))))
              ((WHILE IF THEN ELIF ELSE FI FOR IN DO DONE EXPORT CASE ESAC) (list val))
              ((BANG) (list "!"))
              (else (error "expected word or string token" tok))
        ) ;case
      ) ;let
    ) ;define

    (define (parts->arg parts)
      (let* ((head (car parts))
             (tail (cdr parts))
             (tilde?
               (or (null? tail) (not (equal? (token-val head) "~")))
             ) ;tilde?
             (first (part-elements head tilde?))
            ) ;
        (elems->arg
          (if (null? tail)
            first
            (append first (apply append (map (lambda (part) (part-elements part #f)) tail)))
          ) ;if
        ) ;elems->arg
      ) ;let*
    ) ;define

    (define (restore-glob-sentinel str)
      (string-replace
        (string-replace (string-replace (string-replace str (string #\x0003) "*") (string #\x0004) "?")
          (string #\x0005)
          "["
        ) ;string-replace
        (string #\x0006)
        "]"
      ) ;string-replace
    ) ;define

    (define (literal-glob-fragment? str)
      (and (string? str) (not (string=? (restore-glob-sentinel str) str)))
    ) ;define

    (define (glob-fragment-text elem)
      (cond ((sh-path? elem) (glob-fragment-text (sh-path-value elem)))
            ((string? elem)
             (let loop
               ((i 0) (acc '()))
               (if (= i (string-length elem))
                 (apply string-append (reverse acc))
                 (let ((c (string-ref elem i)))
                   (loop (+ i 1) (cons (if (sentinel-char? c) "x" (string c)) acc))
                 ) ;let
               ) ;if
             ) ;let
            ) ;
            (else "x")
      ) ;cond
    ) ;define

    (define (glob-mark-element? elem)
      (or (and (string? elem)
            (not (literal-glob-fragment? elem))
            (word-has-active-glob? elem)
          ) ;and
        (and (sh-path? elem) (word-has-active-glob? (sh-path-value elem)))
      ) ;or
    ) ;define

    (define (glob-mark-element elem)
      (if (sh-path? elem) (sh-glob (sh-path-value elem)) (sh-glob elem))
    ) ;define

    (define (mixed-glob? arg)
      (and (pair? arg)
        (eq? (car arg) 'sh-concat)
        (word-has-active-glob? (apply string-append (map glob-fragment-text (cdr arg))))
      ) ;and
    ) ;define

    (define (merge-glob-literals elems)
      (let loop
        ((rem elems) (acc '()))
        (cond ((null? rem) (reverse acc))
              ((and (string? (car rem))
                 (pair? acc)
                 (string? (car acc))
                 (or
                   (and (literal-glob-fragment? (car acc)) (not (glob-mark-element? (car rem))))
                   (and (literal-glob-fragment? (car rem)) (not (glob-mark-element? (car acc))))
                 ) ;or
               ) ;and
               (loop (cdr rem) (cons (string-append (car acc) (car rem)) (cdr acc)))
              ) ;
              (else (loop (cdr rem) (cons (car rem) acc)))
        ) ;cond
      ) ;let
    ) ;define

    (define (merge-glob-literals elems)
      (let loop
        ((rem elems) (acc '()))
        (cond ((null? rem) (reverse acc))
              ((and (string? (car rem))
                 (pair? acc)
                 (string? (car acc))
                 (or
                   (and (literal-glob-fragment? (car acc)) (not (glob-mark-element? (car rem))))
                   (and (literal-glob-fragment? (car rem)) (not (glob-mark-element? (car acc))))
                 ) ;or
               ) ;and
               (loop (cdr rem) (cons (string-append (car acc) (car rem)) (cdr acc)))
              ) ;
              (else (loop (cdr rem) (cons (car rem) acc)))
        ) ;cond
      ) ;let
    ) ;define

    (define (fragment-has-bare-glob? text start end)
      (let loop
        ((i start))
        (cond ((= i end) #f)
              ((memv (string-ref text i) '(#\* #\? #\[ #\])) #t)
              (else (loop (+ i 1)))
        ) ;cond
      ) ;let
    ) ;define

    (define (mark-mixed-elems elems text pos)
      (if (null? elems)
        '()
        (let* ((elem (car elems))
               (len
                 (cond ((sh-path? elem) (string-length (sh-path-value elem)))
                       ((string? elem) (string-length elem))
                       (else 1)
                 ) ;cond
               ) ;len
               (end (+ pos len))
               (mark?
                 (and (or (string? elem) (sh-path? elem))
                   (or (sh-path? elem) (not (literal-glob-fragment? elem)))
                   (fragment-has-bare-glob? text pos end)
                 ) ;and
               ) ;mark?
              ) ;
          (cons (if mark? (glob-mark-element elem) elem)
            (mark-mixed-elems (cdr elems) text end)
          ) ;cons
        ) ;let*
      ) ;if
    ) ;define

    (define (mark-mixed-glob arg)
      (if (mixed-glob? arg)
        (cons 'sh-concat
          (merge-glob-literals
            (mark-mixed-elems (cdr arg)
              (apply string-append (map glob-fragment-text (cdr arg)))
              0
            ) ;mark-mixed-elems
          ) ;merge-glob-literals
        ) ;cons
        arg
      ) ;if
    ) ;define

    (define (collapse-literal-concat arg)
      (if (and (pair? arg)
            (eq? (car arg) 'sh-concat)
            (not (mixed-glob? arg))
            (every string? (cdr arg))
          ) ;and
        (elems->arg (list (apply string-append (cdr arg))))
        arg
      ) ;if
    ) ;define

    (define (restore-glob-arg arg)
      (cond ((string? arg) (restore-glob-sentinel arg))
            ((and (pair? arg) (eq? (car arg) 'sh-concat))
             (cons 'sh-concat (map restore-glob-arg (cdr arg)))
            ) ;
            (else arg)
      ) ;cond
    ) ;define

    (define (parse-word-or-string tok)
      (parse-word-or-string* tok #t)
    ) ;define

    ;; glob? 控制是否把含裸 glob 元字符的整词包成 (sh-glob ...)。
    ;; case 分支模式中的 * ? [...] 是模式匹配语义而非 pathname
    ;; expansion，传 #f 以保持普通字面字符串。
    (define (parse-word-or-string* tok glob?)
      (let ((arg (parts->arg (word-parts tok))))
        (let ((marked
                (if (and glob? (token-bare-glob? tok))
                  (cond
                   ((and (string? arg)
                      (not (literal-glob-fragment? arg))
                      (word-has-active-glob? arg)
                    ) ;and
                    (sh-glob arg)
                   ) ;
                   ((and (sh-path? arg) (word-has-active-glob? (sh-path-value arg)))
                    (sh-glob (sh-path-value arg))
                   ) ;
                   (else (mark-mixed-glob arg))
                  ) ;cond
                  arg
                ) ;if
              ) ;marked
             ) ;
          (restore-glob-arg
            (if (and (memq (token-type tok) '(STRING WORD_PARTS))
                  (pair? marked)
                  (eq? (car marked) 'sh-cmd)
                ) ;and
              (list 'sh-concat marked)
              (collapse-literal-concat marked)
            ) ;if
          ) ;restore-glob-arg
        ) ;let
      ) ;let
    ) ;define

    (define (block-terminator? type)
      (memq type
        '(THEN ELIF ELSE FI DO DONE ESAC DSEMI SEMIAMP DSEMIAMP RPAREN RBRACE)
      ) ;memq
    ) ;define

    (define (parse-tokens tokens)
      (let-values (((ast rem) (parse-seq tokens)))
        (unless (null? rem)
          (error 'value-error "gfsh: unexpected trailing tokens" rem)
        ) ;unless
        ast
      ) ;let-values
    ) ;define

    ;; & 、; 与换行同为命令分隔符：A & B 中 A 后台执行、B 继续解析。
    ;; 末尾/块终止符前的 & 仅把左侧包成 sh-bg。
    (define (parse-seq tokens)
      (let-values (((first rem) (parse-and-or (skip-semi tokens))))
        (let loop
          ((cur first) (toks rem) (seq (list first)))
          (let ((sep
                  (and (not (null? toks)) (memq (token-type (car toks)) '(SEMI AMP
                                                                           NEWLINE)))
                ) ;sep
               ) ;
            (cond
              (sep
                (let* ((bg? (eq? (token-type (car toks)) 'AMP))
                       ;; 分隔符后的 ;/换行一并跳过，避免残留 trailing tokens
                       (next-toks (skip-semi (cdr toks)))
                       (seq2 (cons (if bg? (list 'sh-bg cur) cur) (cdr seq)))
                      ) ;
                  (if
                    (or (null? next-toks) (block-terminator? (token-type (car next-toks))))
                    (values (if (= (length seq2) 1) (car seq2) (cons 'sh-seq (reverse seq2)))
                      next-toks
                    ) ;values
                    ;; 连续分隔符（; 后接换行等）不产生空命令
                    (let-values (((next rem2) (parse-and-or (skip-semi next-toks))))
                      (loop next rem2 (cons next seq2))
                    ) ;let-values
                  ) ;if
                ) ;let*
              ) ;sep
              (else
                (values (if (= (length seq) 1) cur (cons 'sh-seq (reverse seq))) toks)
              ) ;else
            ) ;cond
          ) ;let
        ) ;let
      ) ;let-values
    ) ;define

    (define (combine-node tag cur next)
      (if (and (pair? cur) (eq? (car cur) tag))
        (append cur (list next))
        (list tag cur next)
      ) ;if
    ) ;define

    (define (parse-and-or tokens)
      (let-values (((first rem) (parse-pipe tokens)))
        (let loop
          ((cur first) (toks rem))
          (if (null? toks)
            (values cur toks)
            (case (token-type (car toks))
                  ((AND)
                   (let-values (((next rem2) (parse-pipe (cdr toks))))
                     (loop (combine-node 'sh-and cur next) rem2)
                   ) ;let-values
                  ) ;
                  ((OR)
                   (let-values (((next rem2) (parse-pipe (cdr toks))))
                     (loop (combine-node 'sh-or cur next) rem2)
                   ) ;let-values
                  ) ;
                  ;; AMP 留给 parse-seq 处理（& 与 ; 同为命令分隔符）
                  (else (values cur toks))
            ) ;case
          ) ;if
        ) ;let
      ) ;let-values
    ) ;define

    (define (parse-pipe tokens)
      (let-values (((first rem) (parse-unary tokens)))
        (let loop
          ((cur first) (toks rem))
          (if
            (and (not (null? toks)) (eq? (token-type (car toks)) 'PIPE))
            (let-values (((next rem2) (parse-unary (cdr toks))))
              (loop (combine-node 'sh-pipe cur next) rem2)
            ) ;let-values
            (values cur toks)
          ) ;if
        ) ;let
      ) ;let-values
    ) ;define

    (define (parse-unary tokens)
      (if
        (and (not (null? tokens)) (eq? (token-type (car tokens)) 'BANG))
        (let-values (((inner rem) (parse-unary (cdr tokens))))
          (values (list 'sh-not inner) rem)
        ) ;let-values
        (parse-primary tokens)
      ) ;if
    ) ;define

    ;; 函数定义识别：bash 的 `name() {...}` 与 `function name {...}` 两种
    ;; 形式均不被 gfsh 支持。$() 命令替换与 $((...)) 算术展开的 ( 已被
    ;; lexer 在词内吞掉，不会单独成 token，故 WORD 后紧跟 LPAREN 必为
    ;; 函数定义；`function` 作为命令首词亦为函数定义保留字形式。
    (define (function-definition? tokens)
      (cond
       ((and (pair? tokens)
          (eq? (token-type (car tokens)) 'WORD)
          (string=? (token-val (car tokens)) "function")
        ) ;and
        #t
       ) ;
       ((and (pair? tokens)
          (eq? (token-type (car tokens)) 'WORD)
          (pair? (cdr tokens))
          (eq? (token-type (cadr tokens)) 'LPAREN)
        ) ;and
        #t
       ) ;
       (else #f)
      ) ;cond
    ) ;define

    (define (parse-primary tokens)
      (if (null? tokens)
        (error "unexpected end of input")
        (let ((tok (car tokens)))
          (cond ((function-definition? tokens)
                 (error 'value-error
                   "gfsh: function definition is not supported, e.g. 'name() { ... }' and 'function name { ... }'"
                 ) ;error
                ) ;
                ;; case 是保留字：仅在命令位置（parse-primary）识别为
                ;; case 语法；参数位的 case/esac 仍是普通词（parse-word-
                ;; or-string 已接纳 CASE/ESAC），与 bash 语义一致。
                ((eq? (token-type tok) 'CASE) (parse-case tokens))
                (else (case (token-type tok)
                            ((IF) (parse-if tokens))
                            ((FOR) (parse-for tokens))
                            ((WHILE) (parse-while tokens))
                            ((LPAREN) (parse-subshell tokens))
                            ((LBRACE) (parse-command-group-with-redirs tokens))
                            (else (parse-simple-or-env tokens))
                      ) ;case
                ) ;else
          ) ;cond
        ) ;let
      ) ;if
    ) ;define

    ;; 跳过命令分隔符（; 与换行），块边界前可能连续多个
    (define (skip-semi toks)
      (if
        (and (not (null? toks)) (memq (token-type (car toks)) '(SEMI NEWLINE)))
        (skip-semi (cdr toks))
        toks
      ) ;if
    ) ;define

    ;; 分支体必须是非空命令列表（issue #237，与 bash 一致）：
    ;; then/else 后直接跟 ; 或块终止符是语法错误，不得静默当空操作。
    ;; then/else 后紧跟换行合法（多行写法），仅 ; 与块边界非法。
    (define (branch-body-start? type)
      (or (eq? type 'SEMI) (block-terminator? type))
    ) ;define

    (define (check-branch-start toks keyword)
      (when
        (or (null? toks) (branch-body-start? (token-type (car toks))))
        (error (string-append "expected command list after '" keyword "'"))
      ) ;when
    ) ;define

    (define (parse-if-else cond-ast then-ast toks)
      (cond
       ((and (not (null? toks)) (eq? (token-type (car toks)) 'ELSE))
        (check-branch-start (cdr toks) "else")
        (let-values (((else-ast t5) (parse-seq (cdr toks))))
          (let ((t6 (skip-semi t5)))
            (unless
              (and (not (null? t6)) (eq? (token-type (car t6)) 'FI))
              (error "expected 'fi' after else body" t6)
            ) ;unless
            (values (list 'sh-if cond-ast then-ast else-ast) (cdr t6))
          ) ;let
        ) ;let-values
       ) ;
       ;; elif 展开为嵌套 sh-if 作为 else 分支：与 bash 语义等价，
       ;; guard/执行层无需新增节点类型。
       ((and (not (null? toks)) (eq? (token-type (car toks)) 'ELIF))
        (let-values (((elif-ast rest) (parse-if toks)))
          (values (list 'sh-if cond-ast then-ast elif-ast) rest)
        ) ;let-values
       ) ;
       ((and (not (null? toks)) (eq? (token-type (car toks)) 'FI))
        (values (list 'sh-if cond-ast then-ast '(noop)) (cdr toks))
       ) ;
       (else (error "expected 'elif', 'else' or 'fi' in if expression" toks))
      ) ;cond
    ) ;define

    (define (parse-if tokens)
      (let*-values (((cond-ast t1) (parse-seq (cdr tokens))))
        (let ((t2 (skip-semi t1)))
          (unless
            (and (not (null? t2)) (eq? (token-type (car t2)) 'THEN))
            (error "expected 'then' after if condition" t2)
          ) ;unless
          (check-branch-start (cdr t2) "then")
          (let-values (((then-ast t3) (parse-seq (cdr t2))))
            (parse-if-else cond-ast then-ast (skip-semi t3))
          ) ;let-values
        ) ;let
      ) ;let*-values
    ) ;define

    (define (parse-for-body var-name items toks)
      (unless
        (and (not (null? toks)) (eq? (token-type (car toks)) 'DO))
        (error "expected 'do' in for loop" toks)
      ) ;unless
      (let-values (((body rem) (parse-seq (cdr toks))))
        (let ((rem2 (skip-semi rem)))
          (unless
            (and (not (null? rem2)) (eq? (token-type (car rem2)) 'DONE))
            (error "expected 'done' in for loop" rem2)
          ) ;unless
          (values (list 'sh-for var-name (cons 'sh-list (reverse items)) body) (cdr rem2))
        ) ;let
      ) ;let-values
    ) ;define

    (define (parse-for tokens)
      (when (null? (cdr tokens))
        (error 'value-error "gfsh: for 后缺少循环变量")
      ) ;when
      (let* ((toks (cdr tokens))
             (var-tok (car toks))
             (var-name (token-val var-tok))
             (toks2 (cdr toks))
            ) ;
        (unless (eq? (token-type var-tok) 'WORD)
          (error 'value-error "gfsh: for 循环变量必须是普通词" var-tok)
        ) ;unless
        (unless
          (and (not (null? toks2)) (eq? (token-type (car toks2)) 'IN))
          (error "expected 'in' after for variable" toks2)
        ) ;unless
        (let collect
          ((cur (cdr toks2)) (items '()))
          (cond ((null? cur) (error "unexpected end of for loop"))
                ((memq (token-type (car cur)) '(SEMI NEWLINE DO))
                 (parse-for-body var-name items (skip-semi cur))
                ) ;
                (else
                  (collect (cdr cur) (cons (parse-word-or-string (car cur)) items))
                ) ;else
          ) ;cond
        ) ;let
      ) ;let*
    ) ;define

    ;; while 循环解析为 (sh-while cond body)，结构同 sh-if：
    ;; while COND; do BODY; done。gfsh 执行层不支持 while，会在
    ;; sh-stem-eval 时明确报错；但解析阶段必须成功产出 sh-while 节点，
    ;; 否则 guard 会对任何含 while 的命令整条拦截（无法分析其中命令）。
    (define (parse-while tokens)
      (let*-values (((cond-ast t1) (parse-seq (cdr tokens))))
        (let ((t2 (skip-semi t1)))
          (unless
            (and (not (null? t2)) (eq? (token-type (car t2)) 'DO))
            (error "expected 'do' after while condition" t2)
          ) ;unless
          (let-values (((body-ast t3) (parse-seq (cdr t2))))
            (let ((rem (skip-semi t3)))
              (unless
                (and (not (null? rem)) (eq? (token-type (car rem)) 'DONE))
                (error "expected 'done' in while loop" rem)
              ) ;unless
              (values (list 'sh-while cond-ast body-ast) (cdr rem))
            ) ;let
          ) ;let-values
        ) ;let
      ) ;let*-values
    ) ;define

    ;; case 分支的模式词：'*' '?' '[' ']' 在 read-word 中是字面字符，
    ;; 故模式整体成单个 WORD（含引号拼接），无需额外合并。
    (define (case-pattern-word? type)
      (memq type
        '(WORD WORD_PARTS STRING SQUOTE CASE ESAC WHILE IF THEN ELIF ELSE FI FOR
           IN DO DONE EXPORT BANG)
      ) ;memq
    ) ;define

    ;; 收集单个分支的模式列表：pat1 | pat2 | ... 直到 ')'。
    ;; 可选的前导 '('（bash 允许 (pat) 写法）由调用方先行跳过。
    (define (collect-case-patterns toks)
      (let loop
        ((cur toks) (pats '()))
        (cond ((null? cur) (error "expected ')' after case pattern"))
              ((case-pattern-word? (token-type (car cur)))
               (let ((pat (parse-word-or-string* (car cur) #f)) (rest (cdr cur)))
                 (cond ((null? rest) (error "expected ')' after case pattern"))
                       ((eq? (token-type (car rest)) 'PIPE) (loop (cdr rest) (cons pat pats)))
                       ((eq? (token-type (car rest)) 'RPAREN)
                        (values (reverse (cons pat pats)) (cdr rest))
                       ) ;
                       (else (error "expected '|' or ')' after case pattern" rest))
                 ) ;cond
               ) ;let
              ) ;
              (else (error "expected case pattern" cur))
        ) ;cond
      ) ;let
    ) ;define

    ;; 分支体后的终止符：;; 正常结束；;& 与 ;;& 是 bash 4+ 的
    ;; fall-through 形式，明确报不支持而非静默当作 ;;。
    ;; 返回剩余 tokens（esac 前可无终止符，bash 允许末分支省略 ;;）。
    (define (case-clause-end toks)
      (let ((cur (skip-semi toks)))
        (cond ((null? cur) (error "expected 'esac' in case expression"))
              ((eq? (token-type (car cur)) 'DSEMI) (skip-semi (cdr cur)))
              ((memq (token-type (car cur)) '(SEMIAMP DSEMIAMP))
               (error 'value-error "gfsh: ';&' and ';;&' case terminators are not supported")
              ) ;
              (else cur)
        ) ;cond
      ) ;let
    ) ;define

    ;; 分支体扫描模式：parse-simple-or-env 仅在扫描 case 分支体时把
    ;; ESAC 当作无条件终止符（esac 前允许省略 ;;，不能作为参数被
    ;; 吞掉）；普通上下文（echo esac）中 ESAC 仍是普通参数词。
    (define case-body-mode (make-parameter #f))

    ;; 分支体不用 parse-seq：其基线分流会把 esac 当作下一条命令的
    ;; 首词吞掉（与 then/fi 不同，esac 前允许省略 ;;）。这里逐条
    ;; parse-and-or 并用 & 包 sh-bg，遇 ESAC/DSEMI/;&/;;& 即停，
    ;; 分支体内的 if/for 等复合命令仍由 parse-primary 完整消费。
    (define (parse-case-body toks)
      (parameterize ((case-body-mode #t))
        (parse-case-body-inner toks)
      ) ;parameterize
    ) ;define

    ;; 分支体首词若是 THEN/ELIF/ELSE/FI/DO/DONE 这类保留字，
    ;; parse-simple-or-env 在 words 为空时会把它当停止符原样返回 noop 且
    ;; 不消费该 token，导致 parse-and-or 返回未前进的 rem；若不在此拦截，
    ;; else 分支会反复以同一 cur 调 parse-and-or 形成死循环。
    ;; bash 同样把这些视为分支体内的语法错误，故直接报错。
    (define (case-body-illegal-head? type)
      (memq type '(THEN ELIF ELSE FI DO DONE))
    ) ;define

    (define (parse-case-body-inner toks)
      (let loop
        ((cur (skip-semi toks)) (cmds '()))
        (cond
         ((or (null? cur) (memq (token-type (car cur)) '(ESAC DSEMI SEMIAMP
                                                          DSEMIAMP)))
          (values
            (cond ((null? cmds) '(noop))
                  ((null? (cdr cmds)) (car cmds))
                  (else (cons 'sh-seq (reverse cmds)))
            ) ;cond
            cur
          ) ;values
         ) ;
         ((case-body-illegal-head? (token-type (car cur)))
          (error 'value-error
            (string-append "gfsh: case 分支体不能以保留字 '"
              (token-val (car cur))
              "' 开头"
            ) ;string-append
            cur
          ) ;error
         ) ;
         (else
           (let-values (((cmd rem) (parse-and-or cur)))
             (cond ((null? rem) (loop rem (cons cmd cmds)))
                   ((eq? (token-type (car rem)) 'AMP)
                    (loop (skip-semi (cdr rem)) (cons (list 'sh-bg cmd) cmds))
                   ) ;
                   ;; parse-and-or 未前进（rem 与 cur 同一对象）必为异常
                   ;; token，避免任何遗漏的停止符导致死循环。
                   ((eq? rem cur)
                    (error 'value-error "gfsh: case 分支体出现意外的 token" cur)
                   ) ;
                   (else (loop (skip-semi rem) (cons cmd cmds)))
             ) ;cond
           ) ;let-values
         ) ;else
        ) ;cond
      ) ;let
    ) ;define

    ;; 逐个解析分支直到 esac。空分支体（pat) ;;）解析为 (noop)。
    (define (collect-case-clauses toks)
      (let loop
        ((cur (skip-semi toks)) (clauses '()))
        (cond ((null? cur) (error "expected 'esac' in case expression"))
              ((eq? (token-type (car cur)) 'ESAC) (values (reverse clauses) (cdr cur)))
              (else
                (let* ((cur2 (if (eq? (token-type (car cur)) 'LPAREN) (cdr cur) cur)))
                  (let-values (((pats t1) (collect-case-patterns cur2)))
                    (let-values (((body t2) (parse-case-body t1)))
                      (loop (case-clause-end t2) (cons (list (cons 'sh-list pats) body) clauses))
                    ) ;let-values
                  ) ;let-values
                ) ;let*
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

    ;; case 解析为 (sh-case word clause ...)，clause 为 ((sh-list pat ...) body)。
    ;; 与 sh-while 同策略：解析阶段必须成功产出节点（否则 guard 会对
    ;; 含 case 的命令整条拦截，无法分析分支内命令）；gfsh 执行层不支持
    ;; case，在 sh-stem-eval 时明确报错。
    (define (parse-case tokens)
      (when (null? (cdr tokens))
        (error 'value-error "gfsh: case 后缺少待匹配的词")
      ) ;when
      (let ((word-tok (cadr tokens)))
        (unless (case-pattern-word? (token-type word-tok))
          (error 'value-error "gfsh: case 后必须是待匹配的词" word-tok)
        ) ;unless
        (let ((t1 (skip-semi (cddr tokens))))
          (unless
            (and (not (null? t1)) (eq? (token-type (car t1)) 'IN))
            (error "expected 'in' after case word" t1)
          ) ;unless
          (let-values (((clauses rem) (collect-case-clauses (cdr t1))))
            (values (cons 'sh-case (cons (parse-word-or-string* word-tok #f) clauses)) rem)
          ) ;let-values
        ) ;let
      ) ;let
    ) ;define

    (define (parse-subshell tokens)
      (let loop
        ((cur (cdr tokens)) (cmds '()))
        (cond ((null? cur) (error "unclosed subshell ("))
              ((eq? (token-type (car cur)) 'RPAREN)
               (values (cons 'gfsh (reverse cmds)) (cdr cur))
              ) ;
              ((memq (token-type (car cur)) '(SEMI NEWLINE)) (loop (cdr cur) cmds))
              (else
                (let-values (((cmd rem) (parse-and-or cur)))
                  (loop rem (cons cmd cmds))
                ) ;let-values
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define (token-before tokens rem)
      (let loop
        ((cur tokens) (prev #f))
        (if (eq? cur rem) prev (loop (cdr cur) (car cur)))
      ) ;let
    ) ;define

    ;; 花括号分组在当前 shell 执行，不隔离 cwd 或变量。
    ;; 用 sh-group 保留结构边界，整组重定向时不会退化为只重定向末条命令。
    (define (parse-command-group tokens)
      (let-values (((body rem) (parse-seq (cdr tokens))))
        (unless
          (and (not (null? rem)) (eq? (token-type (car rem)) 'RBRACE))
          (error 'value-error "gfsh: 命令分组缺少 '}'" tokens)
        ) ;unless
        (when (eq? (car body) 'noop)
          (error 'value-error "gfsh: 命令分组不能为空" tokens)
        ) ;when
        (let ((last-tok (token-before tokens rem)))
          (unless (and last-tok (memq (token-type last-tok) '(SEMI NEWLINE)))
            (error 'value-error "gfsh: 命令分组的 '}' 前需要 ';' 或换行" tokens)
          ) ;unless
        ) ;let
        (values
          (cons 'sh-group (if (eq? (car body) 'sh-seq) (cdr body) (list body)))
          (cdr rem)
        ) ;values
      ) ;let-values
    ) ;define

    ;; 分组后的重定向作用于整组。其余复合命令的重定向解析可沿用同一入口。
    (define (parse-command-group-with-redirs tokens)
      (let-values (((group rem) (parse-command-group tokens)))
        (parse-redirection-tail rem group)
      ) ;let-values
    ) ;define

    (define (assignment-str? str)
      (let ((eq-idx (string-index str #\=)))
        (and eq-idx
          (> eq-idx 0)
          (not (char-numeric? (string-ref str 0)))
          (= (find-var-end str 0 eq-idx) eq-idx)
        ) ;and
      ) ;let
    ) ;define

    ;; 取重定向目标 token：必须存在且为 WORD/STRING/SQUOTE，
    ;; 否则抛可读 value-error，而非 cadr/cddr 原生类型错误。
    (define (redirect-target-tok cur op-str)
      (when (null? (cdr cur))
        (error 'value-error
          (string-append "gfsh: '" op-str "' 后缺少目标文件名")
          (token-val (car cur))
        ) ;error
      ) ;when
      (let ((tok (cadr cur)))
        (unless (memq (token-type tok) '(WORD WORD_PARTS STRING SQUOTE))
          (error 'value-error
            (string-append "gfsh: '" op-str "' 后必须是文件名")
            tok
          ) ;error
        ) ;unless
        tok
      ) ;let
    ) ;define

    (define (heredoc-elements body)
      (let ((len (string-length body)))
        (let loop
          ((p 0) (acc '()))
          (cond
           ((>= p len) (parse-word-elements (apply string-append (reverse acc)) #f))
           ((and (char=? (string-ref body p) #\\)
              (< (+ p 1) len)
              (memv (string-ref body (+ p 1)) '(#\$ #\\ #\` #\newline))
            ) ;and
            (let ((next (string-ref body (+ p 1))))
              (loop (+ p 2) (if (char=? next #\newline) acc (cons (escape-literal next) acc)))
            ) ;let
           ) ;
           ((and (char=? (string-ref body p) #\$)
              (< (+ p 1) len)
              (char=? (string-ref body (+ p 1)) #\()
            ) ;and
            (let ((end (+ 1 (find-subshell-paren body (+ p 2) len))))
              (loop end (cons (substring body p end) acc))
            ) ;let
           ) ;
           (else (loop (+ p 1) (cons (raw-control-piece body p) acc)))
          ) ;cond
        ) ;let
      ) ;let
    ) ;define

    (define (heredoc-target tok)
      (let ((body (token-val tok)))
        (list 'sh-heredoc
          (if (null? (cddr tok)) body (elems->arg (heredoc-elements body)))
        ) ;list
      ) ;let
    ) ;define

    ;; 重定向目标与普通参数走同一展开路径（parse-word-or-string），
    ;; 使 > $OUT / > "$OUT/file" 里的变量/命令替换展开为 sh-ref/sh-concat
    ;; 节点，执行层再展开为实际路径；否则 $OUT 会被当字面文件名落盘。
    (define (redirect-op-and-target cur)
      (case (token-type (car cur))
            ((GT) (list 'sh-out (parse-word-or-string (redirect-target-tok cur ">")) 2))
            ((GTGT)
             (list 'sh-append (parse-word-or-string (redirect-target-tok cur ">>")) 2)
            ) ;
            ((ERR_GT)
             (list 'sh-err (parse-word-or-string (redirect-target-tok cur "2>")) 2)
            ) ;
            ((ERR_STDOUT) (list 'sh-err ''stdout 1))
            ((LT) (list 'sh-in (parse-word-or-string (redirect-target-tok cur "<")) 2))
            ((HEREDOC) (list 'sh-in (heredoc-target (car cur)) 1))
            (else #f)
      ) ;case
    ) ;define

    (define (parse-redirection-tail tokens base-ast)
      (let loop
        ((cur tokens) (redirs '()))
        (let ((r (and (not (null? cur)) (redirect-op-and-target cur))))
          (if r
            (loop (list-tail cur (caddr r)) (cons (list (car r) (cadr r)) redirs))
            (values (apply-redirs redirs base-ast) cur)
          ) ;if
        ) ;let
      ) ;let
    ) ;define

    (define (parse-simple-or-env tokens)
      (let loop
        ((cur tokens) (words '()) (redirs '()))
        (if
          (or (null? cur)
            (memq (token-type (car cur))
              '(SEMI NEWLINE AND OR PIPE AMP RPAREN RBRACE DSEMI SEMIAMP
                 DSEMIAMP)
            ) ;memq
            (and (case-body-mode) (eq? (token-type (car cur)) 'ESAC))
            (and (null? words) (memq (token-type (car cur)) '(THEN ELIF ELSE FI
                                                               DO DONE)))
          ) ;or
          (let ((base-ast (build-command-ast (reverse words))))
            (values (apply-redirs (reverse redirs) base-ast) cur)
          ) ;let
          (case (token-type (car cur))
                ((GT)
                 (let ((tok (redirect-target-tok cur ">")))
                   (loop (cddr cur) words (cons (list 'sh-out (parse-word-or-string tok)) redirs))
                 ) ;let
                ) ;
                ((GTGT)
                 (let ((tok (redirect-target-tok cur ">>")))
                   (loop (cddr cur)
                     words
                     (cons (list 'sh-append (parse-word-or-string tok)) redirs)
                   ) ;loop
                 ) ;let
                ) ;
                ((ERR_GT)
                 (let ((tok (redirect-target-tok cur "2>")))
                   (loop (cddr cur) words (cons (list 'sh-err (parse-word-or-string tok)) redirs))
                 ) ;let
                ) ;
                ((ERR_STDOUT)
                 (loop (cdr cur) words (cons (list 'sh-err (list 'quote 'stdout)) redirs))
                ) ;
                ((LT)
                 (let ((tok (redirect-target-tok cur "<")))
                   (loop (cddr cur) words (cons (list 'sh-in (parse-word-or-string tok)) redirs))
                 ) ;let
                ) ;
                ((HEREDOC)
                 (loop (cdr cur) words (cons (list 'sh-in (heredoc-target (car cur))) redirs))
                ) ;
                (else (loop (cdr cur) (cons (car cur) words) redirs))
          ) ;case
        ) ;if
      ) ;let
    ) ;define

    ;; 每个重定向项形如 (sh-out target)，这里还原为 (sh-out target base-ast)，
    ;; 四种重定向结构相同，统一构造即可。
    (define (apply-redirs redirs base-ast)
      (if (null? redirs)
        base-ast
        (let ((r (car redirs)))
          (apply-redirs (cdr redirs) (list (car r) (cadr r) base-ast))
        ) ;let
      ) ;if
    ) ;define

    (define (parse-assignment tok)
      (let* ((parts (word-parts tok))
             (head (car parts))
             (text (and (eq? (token-type head) 'WORD) (token-val head)))
             (idx (and text (string-index text #\=)))
            ) ;
        (and idx
          (assignment-str? text)
          (let ((value (substring text (+ idx 1) (string-length text))))
            (cons (substring text 0 idx)
              (restore-glob-arg
                (collapse-literal-concat (parts->arg (cons (list 'WORD value) (cdr parts))))
              ) ;restore-glob-arg
            ) ;cons
          ) ;let
        ) ;and
      ) ;let*
    ) ;define

    (define (collect-assignments tokens)
      (let loop
        ((cur tokens) (acc '()))
        (let ((assign (and (pair? cur) (parse-assignment (car cur)))))
          (if assign (loop (cdr cur) (cons assign acc)) (values (reverse acc) cur))
        ) ;let
      ) ;let
    ) ;define

    (define (build-assign pair)
      (list 'sh-set (car pair) (cdr pair))
    ) ;define

    (define (assigns->stem assigns)
      (if (= (length assigns) 1)
        (build-assign (car assigns))
        (cons 'sh-seq (map build-assign assigns))
      ) ;if
    ) ;define

    (define (assign->env-arg pair)
      (let ((var (car pair)) (val (cdr pair)))
        (if (string? val) (string-append var "=" val) (list 'sh-concat var "=" val))
      ) ;let
    ) ;define

    (define (build-command-ast words)
      (cond ((null? words) '(noop))
            ((eq? (token-type (car words)) 'EXPORT)
             (let-values (((assigns rest) (collect-assignments (cdr words))))
               (unless (and (pair? assigns) (null? rest))
                 (error 'value-error "gfsh: export 后必须是 KEY=VALUE 赋值" words)
               ) ;unless
               (assigns->stem assigns)
             ) ;let-values
            ) ;
            (else
              (let-values (((assigns rest) (collect-assignments words)))
                (cond ((null? rest) (assigns->stem assigns))
                      ((pair? assigns)
                       (cons 'env
                         (append (map assign->env-arg assigns) (map parse-word-or-string rest))
                       ) ;cons
                      ) ;
                      (else
                        (let ((head (parse-word-or-string (car rest))))
                          (cons (if (string? head) (string->symbol head) head)
                            (map parse-word-or-string (cdr rest))
                          ) ;cons
                        ) ;let
                      ) ;else
                ) ;cond
              ) ;let-values
            ) ;else
      ) ;cond
    ) ;define

    (define (bash->sh-stem text)
      (let ((tokens (tokenize-bash text)))
        (if (null? tokens) '(noop) (parse-tokens tokens))
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
