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
;; 转义哨兵（issue #242）：反斜杠转义产生的 $ / ~ 若直接以裸字符
;; 合入词文本，展开层无法区分它来自 \$ 还是裸 $，会照常展开。
;; lexer 用 U+0001/U+0002 哨兵标记「此字符来自转义」，parser 据此
;; 还原为字面片段；glob 元字符的 U+0003..U+0006 哨兵保留至词级归一化。
;; 哨兵是词文本的内部表示，不得泄漏到 AST/输出。
(define-library (liii gfsh escape)
  (import (scheme base) (scheme char) (liii gfsh heredoc))
  (export escaped-dollar escaped-tilde sentinel-char? escape-literal
    restore-literal restore-literal-all raw-control-piece skip-subshell-span
  ) ;export
  (begin

    (define escaped-dollar (string #\x0001))
    (define escaped-tilde (string #\x0002))
    (define escaped-star (string #\x0003))
    (define escaped-question (string #\x0004))
    (define escaped-open-bracket (string #\x0005))
    (define escaped-close-bracket (string #\x0006))

    (define (sentinel-char? c)
      (and (memv c '(#\x0001 #\x0002 #\x0003 #\x0004 #\x0005 #\x0006)) #t)
    ) ;define

    ;; 转义产生的字符：$、~ 与 glob 元字符需要哨兵保护，避免展开层
    ;; 丢失其字面来源；其余字符在展开层本就是字面量。
    (define (escape-literal c)
      (cond ((char=? c #\$) escaped-dollar)
            ((char=? c #\~) escaped-tilde)
            ((char=? c #\*) escaped-star)
            ((char=? c #\?) escaped-question)
            ((char=? c #\[) escaped-open-bracket)
            ((char=? c #\]) escaped-close-bracket)
            (else (string c))
      ) ;cond
    ) ;define

    (define (sentinel-literal c)
      (cond ((char=? c #\x0001) #\$)
            ((char=? c #\x0002) #\~)
            ((char=? c #\x0003) #\*)
            ((char=? c #\x0004) #\?)
            ((char=? c #\x0005) #\[)
            (else #\])
      ) ;cond
    ) ;define

    ;; 哨兵还原为字面字符（parser 侧使用，含单引号内的原生控制字符）
    (define (restore-literal str)
      (let loop
        ((i 0) (acc '()))
        (if (= i (string-length str))
          (apply string-append (reverse acc))
          (let ((c (string-ref str i)))
            (loop (+ i 1)
              (cons
                (string (if (or (char=? c #\x0001) (char=? c #\x0002))
                          (if (char=? c #\x0001) #\$ #\~)
                          c
                        ) ;if
                ) ;string
                acc
              ) ;cons
            ) ;loop
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    (define (restore-literal-all str)
      (let loop
        ((i 0) (acc '()))
        (if (= i (string-length str))
          (apply string-append (reverse acc))
          (let ((c (string-ref str i)))
            (loop (+ i 1)
              (cons (string (if (sentinel-char? c) (sentinel-literal c) c)) acc)
            ) ;loop
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    ;; 引号段整体跳读：从开引号 p 起返回闭引号之后的下标（未闭合返回
    ;; len）。双引号内 \ 仅在 $ ` " \ 换行 前吃掉转义（与 lexer 一致）；
    ;; 双引号内 $(...) 递归按完整 shell 语法配对（bash 语义），引号内的
    ;; 裸括号不影响外层 $() 配对。lexer 跳读与 parser 定位 $() 共用。
    (define (skip-quoted-span text p len)
      (let ((q (string-ref text p)))
        (let loop
          ((i (+ p 1)))
          (cond ((>= i len) len)
                ((char=? (string-ref text i) q) (+ i 1))
                ((char=? (string-ref text i) #\\)
                 (loop
                   (if
                     (or (char=? q #\')
                       (>= (+ i 1) len)
                       (not (memv (string-ref text (+ i 1)) '(#\$ #\` #\" #\\
                                                              #\newline)))
                     ) ;or
                     (+ i 1)
                     (+ i 2)
                   ) ;if
                 ) ;loop
                ) ;
                ((and (char=? q #\")
                   (char=? (string-ref text i) #\$)
                   (< (+ i 1) len)
                   (char=? (string-ref text (+ i 1)) #\()
                 ) ;and
                 (loop (or (skip-subshell-span text (+ i 1) len) len))
                ) ;
                (else (loop (+ i 1)))
          ) ;cond
        ) ;let
      ) ;let
    ) ;define

    ;; $() 配对跳读：p 指向 '('，返回匹配 ')' 之后的下标；未闭合
    ;; 返回 #f（闭合 ')' 在末尾时返回值恰为 len，不能用 len 判未闭合）。
    ;; 引号内、\x 转义的括号不参与配对，词位 # 注释跳到行尾。
    (define (skip-subshell-span text p len)
      (let loop
        ((i (+ p 1)) (depth 1) (word-start? #t))
        (cond ((>= i len) #f)
              ((char=? (string-ref text i) #\\) (loop (min (+ i 2) len) depth #f))
              ((memv (string-ref text i) '(#\" #\'))
               (loop (skip-quoted-span text i len) depth #f)
              ) ;
              ((and word-start? (char=? (string-ref text i) #\#))
               (loop (skip-comment-span text i len) depth #t)
              ) ;
              ((and (< (+ i 1) len)
                 (char=? (string-ref text i) #\<)
                 (char=? (string-ref text (+ i 1)) #\<)
               ) ;and
               (if
                 (and (< (+ i 2) len) (char=? (string-ref text (+ i 2)) #\<))
                 (loop (+ i 3) depth #t)
                 (let-values (((tok next) (read-heredoc text i len)))
                   (loop next depth #t)
                 ) ;let-values
               ) ;if
              ) ;
              ((char=? (string-ref text i) #\() (loop (+ i 1) (+ depth 1) #t))
              ((char=? (string-ref text i) #\))
               (if (= depth 1) (+ i 1) (loop (+ i 1) (- depth 1) #f))
              ) ;
              ;; 空白/分隔符后重新回到词首（影响 # 注释判定），
              ;; 必须放在 ( ) 分支之后，否则 ( 不走配对计深。
              ((let ((c (string-ref text i)))
                 (or (char-whitespace? c) (memv c '(#\; #\& #\|)))
               ) ;let
               (loop (+ i 1) depth #t)
              ) ;
              (else (loop (+ i 1) depth #f))
        ) ;cond
      ) ;let
    ) ;define

    (define (skip-comment-span text p len)
      (let loop
        ((i p))
        (if (or (>= i len) (char=? (string-ref text i) #\newline)) i (loop (+ i 1)))
      ) ;let
    ) ;define

    ;; 源文本中的原生 U+0001/U+0002 与哨兵同形，读词时视同转义保护
    ;; （前置反斜杠），保证 parser 还原为字面量而不与哨兵混淆。
    (define (raw-control-piece text p)
      (let ((c (string-ref text p)))
        (if (sentinel-char? c) (string-append "\\" (escape-literal c)) (string c))
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
