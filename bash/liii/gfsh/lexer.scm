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

(define-library (liii gfsh lexer)
  (import (scheme base) (scheme char))
  (export tokenize-bash)
  (begin

    (define (special-char? c)
      (or (char-whitespace? c)
        ;; '[' ']' 仅在 case 模式上下文（由 read-pattern 处理）断词，
        ;; 普通词中的 [ ] 仍是字面字符（如 test 的 [、git 的 HEAD@[1]），
        ;; 避免破坏既有分词。'*' '?' 同样留在词内。
        (memv c '(#\& #\| #\; #\> #\< #\( #\) #\{ #\} #\" #\' #\`))
      ) ;or
    ) ;define

    (define (heredoc-find-eol text cur len)
      (let loop
        ((end cur))
        (if (or (= end len) (char=? (string-ref text end) #\newline))
          end
          (loop (+ end 1))
        ) ;if
      ) ;let
    ) ;define

    (define (heredoc-read-body text p len marker)
      (let loop
        ((cur p) (acc '()))
        (if (>= cur len)
          (cons (apply string-append (reverse acc)) cur)
          (let* ((end (heredoc-find-eol text cur len))
                 (line (substring text cur end))
                 (next-p (if (= end len) end (+ end 1)))
                ) ;
            (if (string=? line marker)
              (cons (apply string-append (reverse acc)) next-p)
              (loop next-p (cons (if (= end len) line (string-append line "\n")) acc))
            ) ;if
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

    (define (read-heredoc-content text pos marker)
      (let ((len (string-length text)))
        (let loop
          ((p pos))
          (cond ((>= p len) (cons "" p))
                ((char=? (string-ref text p) #\newline)
                 (heredoc-read-body text (+ p 1) len marker)
                ) ;
                (else (loop (+ p 1)))
          ) ;cond
        ) ;let
      ) ;let
    ) ;define

    (define (skip-subshell-in-word text pos len)
      (let loop
        ((p (+ pos 2)) (depth 1))
        (cond ((>= p len) p)
              ((char=? (string-ref text p) #\() (loop (+ p 1) (+ depth 1)))
              ((char=? (string-ref text p) #\))
               (if (= depth 1) (+ p 1) (loop (+ p 1) (- depth 1)))
              ) ;
              (else (loop (+ p 1) depth))
        ) ;cond
      ) ;let
    ) ;define

    ;; 进程替换 <(...) 的右括号定位：从 '<' 后的 '(' 起算，
    ;; 跳过配对括号（含嵌套 <(<(...)>)），返回匹配 ')' 之后的下标。
    ;; 未闭合则抛 value-error，避免静默吞掉后续命令。
    (define (skip-procsub-paren text pos len)
      (let loop
        ((p (+ pos 2)) (depth 1))
        (cond ((>= p len) (error 'value-error "gfsh: 未闭合的进程替换 '<('"))
              ((char=? (string-ref text p) #\() (loop (+ p 1) (+ depth 1)))
              ((char=? (string-ref text p) #\))
               (if (= depth 1) (+ p 1) (loop (+ p 1) (- depth 1)))
              ) ;
              (else (loop (+ p 1) depth))
        ) ;cond
      ) ;let
    ) ;define

    (define (skip-braced-expansion-in-word text pos len)
      (let loop
        ((p (+ pos 2)))
        (cond ((>= p len) p)
              ((char=? (string-ref text p) #\}) (+ p 1))
              (else (loop (+ p 1)))
        ) ;cond
      ) ;let
    ) ;define

    (define (classify-word w escaped?)
      (let ((kw
              (and (not escaped?)
                (assoc w
                  '(("if" . IF)
                    ("then" . THEN)
                    ("elif" . ELIF)
                    ("else" . ELSE)
                    ("fi" . FI)
                    ("for" . FOR)
                    ("while" . WHILE)
                    ("in" . IN)
                    ("do" . DO)
                    ("done" . DONE)
                    ("case" . CASE)
                    ("esac" . ESAC)
                    ("export" . EXPORT))
                ) ;assoc
              ) ;and
            ) ;kw
           ) ;
        (if kw (list (cdr kw) w) (list 'WORD w))
      ) ;let
    ) ;define

    ;; bash 语义：双引号内反斜杠仅在 $ ` " \ 换行 之前保留转义含义
    ;; （吃掉反斜杠）；其余情况反斜杠是字面字符。否则 "a\|b" 会被
    ;; 误吞成 "a|b"，破坏 grep 的 \| 交替等模式。
    (define (double-quote-escapable? c)
      (memv c '(#\$ #\` #\" #\\ #\newline))
    ) ;define

    (define (read-double-quote text pos len)
      (let loop
        ((p (+ pos 1)) (acc '()))
        (cond ((>= p len) (error "unterminated double quote" text))
              ((and (char=? (string-ref text p) #\\)
                 (< (+ p 1) len)
                 (double-quote-escapable? (string-ref text (+ p 1)))
               ) ;and
               (loop (+ p 2) (cons (string (string-ref text (+ p 1))) acc))
              ) ;
              ((char=? (string-ref text p) #\")
               (values (list 'STRING (apply string-append (reverse acc))) (+ p 1))
              ) ;
              (else
                (loop (+ p 1) (cons (string (string-ref text p)) acc))
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define (read-delimited text pos len close-char token-tag err-msg)
      (let loop
        ((p (+ pos 1)))
        (cond ((>= p len) (error err-msg text))
              ((char=? (string-ref text p) close-char)
               (values (list token-tag (substring text (+ pos 1) p)) (+ p 1))
              ) ;
              (else (loop (+ p 1)))
        ) ;cond
      ) ;let
    ) ;define

    (define (read-single-quote text pos len)
      (read-delimited text pos len #\' 'SQUOTE "unterminated single quote")
    ) ;define

    (define (read-backtick text pos len)
      (read-delimited text pos len #\` 'BACKTICK "unterminated backtick")
    ) ;define

    ;; 词中的 { / } 是普通字面字符（bash 不对非 $ 引导的花括号做配对，
    ;; 如 git 的 @{u}、HEAD@{1}）；词首 { 的分组判定由 scan-token 负责。
    (define (brace-in-word? text p pos)
      (and (> p pos) (memv (string-ref text p) '(#\{ #\})))
    ) ;define

    (define (line-continuation-end text p len)
      (let loop
        ((cur (+ p 1)))
        (if (and (< cur len) (char-whitespace? (string-ref text cur)))
          (loop (+ cur 1))
          cur
        ) ;if
      ) ;let
    ) ;define

    ;; bash 的 { 是保留字而非元字符：仅在词首且后跟空白/分隔符
    ;; （; & | ( ) < > 换行或行尾）时才构成命令分组，否则是普通词
    ;; （find -exec 的 {}、{a,b} 花括号展开、{echo x;} 紧凑形式均
    ;; 按字面处理，与 bash 一致）。单独的 } 仍是分组结束元字符。
    (define (brace-group-open? text pos len)
      (or (= (+ pos 1) len)
        (let ((next (string-ref text (+ pos 1))))
          (or (char-whitespace? next) (memv next '(#\; #\& #\| #\( #\) #\< #\>)))
        ) ;let
      ) ;or
    ) ;define

    (define (word-result acc escaped? p)
      (values (classify-word (apply string-append (reverse acc)) escaped?) p)
    ) ;define

    (define (read-word text pos len)
      (let loop
        ((p pos) (acc '()) (escaped? #f))
        (cond ((>= p len) (word-result acc escaped? p))
              ((char=? (string-ref text p) #\\)
               (cond ((>= (+ p 1) len) (word-result acc escaped? len))
                     ((char=? (string-ref text (+ p 1)) #\newline)
                      (loop (line-continuation-end text p len) acc escaped?)
                     ) ;
                     (else
                       (loop (+ p 2) (cons (string (string-ref text (+ p 1))) acc) #t)
                     ) ;else
               ) ;cond
              ) ;
              ((and (char=? (string-ref text p) #\$)
                 (< (+ p 1) len)
                 (char=? (string-ref text (+ p 1)) #\()
               ) ;and
               (let ((end-p (skip-subshell-in-word text p len)))
                 (loop end-p (cons (substring text p end-p) acc) escaped?)
               ) ;let
              ) ;
              ((and (char=? (string-ref text p) #\$)
                 (< (+ p 1) len)
                 (char=? (string-ref text (+ p 1)) #\{)
               ) ;and
               (let ((end-p (skip-braced-expansion-in-word text p len)))
                 (loop end-p (cons (substring text p end-p) acc) escaped?)
               ) ;let
              ) ;
              ((or (brace-in-word? text p pos)
                 ;; 词首 { 已由 scan-token 判定为非分组，按字面字符合入词中
                 (and (= p pos) (char=? (string-ref text p) #\{))
               ) ;or
               (loop (+ p 1) (cons (string (string-ref text p)) acc) escaped?)
              ) ;
              ((special-char? (string-ref text p)) (word-result acc escaped? p))
              (else
                (loop (+ p 1) (cons (string (string-ref text p)) acc) escaped?)
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

    ;; here-string <<< "s"：内容来自随后的引号串/词（附尾部换行，
    ;; 与 bash 一致），而非多行 heredoc 正文。不区分 <<< 会把第三个 <
    ;; 当 marker、内容静默丢成空串。
    (define (read-herestring text pos len)
      (let ((p2
              (let skip-sp
                ((cur (+ pos 3)))
                (if (and (< cur len) (memv (string-ref text cur) '(#\space
                                                                   #\tab)))
                  (skip-sp (+ cur 1))
                  cur
                ) ;if
              ) ;let
            ) ;p2
           ) ;
        (when (>= p2 len)
          (error 'value-error "gfsh: '<<<' 后缺少内容")
        ) ;when
        (let-values (((tok next-p)
                      (case (string-ref text p2)
                            ((#\") (read-double-quote text p2 len))
                            ((#\') (read-single-quote text p2 len))
                            (else (read-word text p2 len))
                      ) ;case
                     ) ;
                    ) ;
          (values (list 'HEREDOC (string-append (cadr tok) "\n")) next-p)
        ) ;let-values
      ) ;let
    ) ;define

    (define (read-heredoc text pos len)
      (let* ((p (+ pos 2))
             (p2
               (let skip-sp
                 ((cur p))
                 (if (and (< cur len) (char=? (string-ref text cur) #\space))
                   (skip-sp (+ cur 1))
                   cur
                 ) ;if
               ) ;let
             ) ;p2
             (p-end
               (let find-marker
                 ((cur p2))
                 (if (or (>= cur len) (char-whitespace? (string-ref text cur)))
                   cur
                   (find-marker (+ cur 1))
                 ) ;if
               ) ;let
             ) ;p-end
             (marker (substring text p2 p-end))
             (res (read-heredoc-content text p-end marker))
            ) ;
        (values (list 'HEREDOC (car res)) (cdr res))
      ) ;let*
    ) ;define

    (define (skip-comment text pos len)
      (let loop
        ((p pos))
        (if (or (>= p len) (char=? (string-ref text p) #\newline)) p (loop (+ p 1)))
      ) ;let
    ) ;define

    (define (scan-token text pos len)
      (let ((c (string-ref text pos)))
        (case c
          ;; 换行是命令分隔符（heredoc 内容由 read-heredoc 整体消费，
          ;; 不会进入这里），否则多行脚本后续命令会被当作前条参数
          ((#\newline) (values (list 'NEWLINE "\n") (+ pos 1)))
          ((#\#) (values #f (skip-comment text pos len)))
          ((#\&)
           (if
             (and (< (+ pos 1) len) (char=? (string-ref text (+ pos 1)) #\&))
             (values (list 'AND "&&") (+ pos 2))
             (values (list 'AMP "&") (+ pos 1))
           ) ;if
          ) ;
          ((#\|)
           (if
             (and (< (+ pos 1) len) (char=? (string-ref text (+ pos 1)) #\|))
             (values (list 'OR "||") (+ pos 2))
             (values (list 'PIPE "|") (+ pos 1))
           ) ;if
          ) ;
          ((#\;)
           ;; case 分支终止符 ;; / ;& / ;;&：;& 与 ;;& 是 bash 4+ 的
           ;; fall-through 形式，一并识别供 parser 明确报不支持。
           (cond
            ((and (< (+ pos 2) len)
               (char=? (string-ref text (+ pos 1)) #\;)
               (char=? (string-ref text (+ pos 2)) #\&)
             ) ;and
             (values (list 'DSEMIAMP ";;&") (+ pos 3))
            ) ;
            ((and (< (+ pos 1) len) (char=? (string-ref text (+ pos 1)) #\;))
             (values (list 'DSEMI ";;") (+ pos 2))
            ) ;
            ((and (< (+ pos 1) len) (char=? (string-ref text (+ pos 1)) #\&))
             (values (list 'SEMIAMP ";&") (+ pos 2))
            ) ;
            (else (values (list 'SEMI ";") (+ pos 1)))
           ) ;cond
          ) ;
          ((#\() (values (list 'LPAREN "(") (+ pos 1)))
          ((#\)) (values (list 'RPAREN ")") (+ pos 1)))
          ((#\{)
           (if (brace-group-open? text pos len)
             (values (list 'LBRACE "{") (+ pos 1))
             (read-word text pos len)
           ) ;if
          ) ;
          ((#\}) (values (list 'RBRACE "}") (+ pos 1)))
          ((#\!)
           ;; `!` 仅在词首且独立（后跟空白/元字符）时是命令否定（BANG）；
           ;; `!=`、`!foo` 等词首 `!` 紧跟普通字符时是普通字面量，并入 WORD。
           (if
             (and (< (+ pos 1) len) (not (special-char? (string-ref text (+ pos 1)))))
             (read-word text pos len)
             (values (list 'BANG "!") (+ pos 1))
           ) ;if
          ) ;
          ((#\>)
           (if
             (and (< (+ pos 1) len) (char=? (string-ref text (+ pos 1)) #\>))
             (values (list 'GTGT ">>") (+ pos 2))
             (values (list 'GT ">") (+ pos 1))
           ) ;if
          ) ;
          ((#\<)
           (cond
            ((and (< (+ pos 2) len)
               (char=? (string-ref text (+ pos 1)) #\<)
               (char=? (string-ref text (+ pos 2)) #\<)
             ) ;and
             (read-herestring text pos len)
            ) ;
            ((and (< (+ pos 1) len) (char=? (string-ref text (+ pos 1)) #\<))
             (read-heredoc text pos len)
            ) ;
            ;; 输入进程替换 <(...)：作为独立词产出 PROCSUB_IN token，
            ;; 内部为完整命令文本（交 parser 递归解析）。
            ((and (< (+ pos 1) len) (char=? (string-ref text (+ pos 1)) #\())
             (let ((end-p (skip-procsub-paren text pos len)))
               (values (list 'PROCSUB_IN (substring text (+ pos 2) (- end-p 1))) end-p)
             ) ;let
            ) ;
            (else (values (list 'LT "<") (+ pos 1)))
           ) ;cond
          ) ;
          ((#\") (read-double-quote text pos len))
          ((#\') (read-single-quote text pos len))
          ((#\`) (read-backtick text pos len))
          ((#\2)
           (if
             (and (< (+ pos 1) len) (char=? (string-ref text (+ pos 1)) #\>))
             (if
               (and (< (+ pos 3) len)
                 (char=? (string-ref text (+ pos 2)) #\&)
                 (char=? (string-ref text (+ pos 3)) #\1)
               ) ;and
               (values (list 'ERR_STDOUT "2>&1") (+ pos 4))
               (values (list 'ERR_GT "2>") (+ pos 2))
             ) ;if
             (read-word text pos len)
           ) ;if
          ) ;
          (else (if (char-whitespace? c) (values #f (+ pos 1)) (read-word text pos len)))
        ) ;case
      ) ;let
    ) ;define

    (define (tokenize-bash text)
      (let ((len (string-length text)))
        (let loop
          ((pos 0) (tokens '()))
          (if (>= pos len)
            (reverse tokens)
            (let-values (((tok next-p) (scan-token text pos len)))
              (if tok (loop next-p (cons tok tokens)) (loop next-p tokens))
            ) ;let-values
          ) ;if
        ) ;let
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
