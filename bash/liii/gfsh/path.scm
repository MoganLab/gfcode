;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; sh-path：Bash domain 中描述明显路径形态的 AST 节点。
;;
;; sh-path 只表达“这个 Shell word 具有路径形态”，不决定参数用途、读写权限
;; 或平台转换。默认展开保留原始路径字符串（如 "/tmp/a.txt"），不调用任何
;; Windows 路径映射。是否对路径做平台替换由具体命令语义和执行层决定。
;;
;; 节点形式：(sh-path <path-string>)，例如 (sh-path "/tmp/a.txt")。

(define-library (liii gfsh path)
  (import (scheme base) (scheme char) (liii os) (liii path) (liii string))
  (export sh-path sh-path? sh-path-value sh-path-like-string?)
  (begin

    (define (sh-path path)
      (list 'sh-path path)
    ) ;define

    (define (sh-path? node)
      (and (pair? node)
        (eq? (car node) 'sh-path)
        (pair? (cdr node))
        (string? (cadr node))
      ) ;and
    ) ;define

    (define (sh-path-value node)
      (cadr node)
    ) ;define

    ;; 判断字符串是否具有明显的路径形态，可用于 parser 标记 sh-path。
    ;; 覆盖：POSIX 绝对路径（/...）、MSYS 单字母盘符（/c、/c/...）、
    ;; Windows 原生绝对路径（C:/、C:\...）、明确相对路径（./、../）。
    ;; 不覆盖：普通文件名、URL、命令选项（--dry-run、-r）、多段相对路径
    ;; （foo/bar，存在歧义）。/dev/null 保留为普通字符串，由重定向层单独处理。
    (define (sh-path-like-string? s)
      (and (string? s)
        (> (string-length s) 0)
        (cond
          ;; POSIX 绝对路径 / MSYS 盘符 / /tmp：均以 / 开头。
          ((char=? (string-ref s 0) #\/) #t)
          ;; Windows 原生绝对路径：盘符 + : + 分隔符，如 C:/ C:\
          ((and (>= (string-length s) 3)
             (char-alphabetic? (string-ref s 0))
             (char=? (string-ref s 1) #\:)
             (or (char=? (string-ref s 2) #\/) (char=? (string-ref s 2) #\\))
           ) ;and
           #t
          ) ;
          ;; 明确相对路径 ./ ../
          ((string-starts? s "./") #t)
          ((string-starts? s "../") #t)
          (else #f)
        ) ;cond
      ) ;and
    ) ;define

  ) ;begin
) ;define-library
