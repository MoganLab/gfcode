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
;; 还原为字面片段。哨兵是词文本的内部表示，不得泄漏到 AST/输出。
(define-library (liii gfsh escape)
  (import (scheme base))
  (export escaped-dollar escaped-tilde sentinel-char? escape-literal
    restore-literal raw-control-piece
  ) ;export
  (begin

    (define escaped-dollar (string #\x0001))
    (define escaped-tilde (string #\x0002))

    (define (sentinel-char? c)
      (or (char=? c #\x0001) (char=? c #\x0002))
    ) ;define

    ;; 转义产生的字符：$ 与 ~ 需要哨兵保护（会触发展开），其余字符
    ;; 在展开层本就是字面量，直接合入词文本。
    (define (escape-literal c)
      (cond ((char=? c #\$) escaped-dollar)
            ((char=? c #\~) escaped-tilde)
            (else (string c))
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
                (string (if (sentinel-char? c) (if (char=? c #\x0001) #\$ #\~) c))
                acc
              ) ;cons
            ) ;loop
          ) ;let
        ) ;if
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
