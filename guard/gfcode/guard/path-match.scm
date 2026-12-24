;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; 路径前缀匹配子系统：@tmpdir / @workspace 记号展开、相对 cwd 规范化、
;; 按路径分量逐段比较，以及符号链接物理落点判定。供 (gfcode guard policy)
;; 在 filter 谓词之外完成前缀与写目标的解析。

(define-library (gfcode guard path-match)
  (import (scheme base)
    (scheme char)
    (liii os)
    (liii path)
    (liii path stat)
    (liii string)
    (srfi srfi-13)
    (liii gfsh state)
  ) ;import
  (export expand-tmpdir resolve-against resolve-entry-against parts-prefix?
    physical-path prefix-path normalize-windows-permission-path
  ) ;export
  (begin

    (define %tmpdir-token "@tmpdir")

    (define (tmpdir-root)
      (sh-tmp-dir)
    ) ;define

    (define (path-separator? char)
      (or (char=? char #\/) (char=? char #\\))
    ) ;define

    (define (tmpdir-token-length raw)
      (let ((token-length (string-length %tmpdir-token)))
        (if
          (and (>= (string-length raw) token-length)
            (string-ci=? (substring raw 0 token-length) %tmpdir-token)
            (or (= (string-length raw) token-length)
              (path-separator? (string-ref raw token-length))
            ) ;or
          ) ;and
          token-length
          #f
        ) ;if
      ) ;let
    ) ;define

    (define (expand-tmpdir raw)
      (let ((token-length (tmpdir-token-length raw)))
        (if token-length (string-append (tmpdir-root) (substring raw token-length)) raw)
      ) ;let
    ) ;define

    (define (resolve-against raw base)
      (let ((expanded (path-expanduser (path raw))))
        (if (path-absolute? expanded)
          (path-resolve expanded)
          (path-resolve (path-join (path base) expanded))
        ) ;if
      ) ;let
    ) ;define

    (define (resolve-entry-against raw base)
      (let ((expanded (path-expanduser (path raw))))
        (let ((abs-path (if (path-absolute? expanded) expanded (path-join (path base) expanded))
              ) ;abs-path
             ) ;
          (let ((name (path-name abs-path)))
            (if (string=? name "..")
              (path-resolve abs-path)
              (path-join (path-resolve (path-parent abs-path)) (path name))
            ) ;if
          ) ;let
        ) ;let
      ) ;let
    ) ;define

    (define (part-equal? left right)
      (if (os-windows?) (string-ci=? left right) (string=? left right))
    ) ;define

    (define (parts-prefix? prefix-parts target-parts)
      (let loop
        ((index 0))
        (cond ((>= index (vector-length prefix-parts)) #t)
              ((>= index (vector-length target-parts)) #f)
              ((part-equal? (vector-ref prefix-parts index) (vector-ref target-parts index))
               (loop (+ index 1))
              ) ;
              (else #f)
        ) ;cond
      ) ;let
    ) ;define

    (define (stat-of target)
      (catch 'file-not-found-error
        (lambda () (path-stat (path->string target)))
        (lambda _ 'missing)
      ) ;catch
    ) ;define

    (define (link-free? target)
      (catch #t
        (lambda ()
          (let loop
            ((current target))
            (let ((st (stat-of current)) (parent (path-parent current)))
              (cond ((eq? st 'missing) (if (path-equals? parent current) #t (loop parent)))
                    ((not st) #f)
                    ((path-stat-symlink? st) #f)
                    ((path-equals? parent current) #t)
                    (else (loop parent))
              ) ;cond
            ) ;let
          ) ;let
        ) ;lambda
        (lambda _ #f)
      ) ;catch
    ) ;define

    (define (physical-path raw cwd)
      (let ((resolved (resolve-against raw cwd)))
        (and (link-free? resolved) resolved)
      ) ;let
    ) ;define

    (define (prefix-path raw cwd)
      (let* ((expanded0 (expand-tmpdir raw))
             (expanded (if (string=? expanded0 "@workspace") "." expanded0))
            ) ;
        (or (physical-path expanded cwd) (resolve-against expanded cwd))
      ) ;let*
    ) ;define

    (define (normalize-windows-permission-path s)
      (sh-map-windows-path s)
    ) ;define

  ) ;begin
) ;define-library
