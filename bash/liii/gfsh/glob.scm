;; Copyright (C) 2026 The Goldfish Scheme Authors
;; Licensed under the MIT License.
;;
;; sh-glob：Bash domain 中标记「含未引用 glob 元字符的活动模式」的 AST 节点。
;;
;; 与 sh-path 同样只描述「该 Shell word 的形态」，不决定参数用途、读写权限
;; 或执行语义。sh-glob 表达：这个词在 bash 中会触发 pathname expansion，
;; gfsh 执行层与 Guard 需据此识别并明确拒绝，而非把它当作字面字符串。
;;
;; 节点形式：(sh-glob <pattern-string>)，例如 (sh-glob "*.log")。
;; 引号内或反斜杠转义的 * ? [...] 不产生此节点，仍为普通字面字符串。

(define-library (liii gfsh glob)
  (import (scheme base))
  (export sh-glob sh-glob? sh-glob-pattern glob-metachar? word-has-active-glob?)
  (begin

    (define (sh-glob pattern)
      (list 'sh-glob pattern)
    ) ;define

    (define (sh-glob? node)
      (and (pair? node)
        (eq? (car node) 'sh-glob)
        (pair? (cdr node))
        (string? (cadr node))
      ) ;and
    ) ;define

    (define (sh-glob-pattern node)
      (cadr node)
    ) ;define

    (define (glob-metachar? c)
      (and (memv c '(#\* #\? #\[)) #t)
    ) ;define

    (define (bracket-class-end s start)
      (let ((len (string-length s)))
        (let ((first
                (if (and (< start len) (memv (string-ref s start) '(#\! #\^)))
                  (+ start 1)
                  start
                ) ;if
              ) ;first
             ) ;
          (if (>= first len)
            #f
            (let ((content (if (char=? (string-ref s first) #\]) (+ first 1) first)))
              (if (>= content len)
                #f
                (let loop
                  ((i content))
                  (cond ((>= i len) #f)
                        ((char=? (string-ref s i) #\]) (+ i 1))
                        (else (loop (+ i 1)))
                  ) ;cond
                ) ;let
              ) ;if
            ) ;let
          ) ;if
        ) ;let
      ) ;let
    ) ;define

    ;; 判断字面字符串是否含活动 glob 元字符：* ? 与有效 [...] 视为活动。
    ;; 残缺的 [（其后无匹配 ]）按字面处理，不触发 glob。
    (define (word-has-active-glob? s)
      (let ((len (string-length s)))
        (let loop
          ((i 0))
          (cond ((>= i len) #f)
                ((or (char=? (string-ref s i) #\*) (char=? (string-ref s i) #\?)) #t)
                ((char=? (string-ref s i) #\[)
                 (if (bracket-class-end s (+ i 1)) #t (loop (+ i 1)))
                ) ;
                (else (loop (+ i 1)))
          ) ;cond
        ) ;let
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
