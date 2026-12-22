;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode guard command touch)
  (import (scheme base) (liii string) (gfcode guard types))
  (export parse-touch touch-permissions)
  (begin

    (define (write-permission path entry?)
      (make-sh-guard-permission 'write path entry?)
    ) ;define

    (define (analysis-error message)
      (error 'sh-guard-analysis-error message)
    ) ;define

    (define (assoc-ref key alist)
      (let ((e (assq key alist)))
        (if e (cdr e) #f)
      ) ;let
    ) ;define

    (define (option-arg? s opt)
      (or (string=? s opt) (string-starts? s (string-append opt "=")))
    ) ;define

    (define (long-no-arg? word)
      (member word
        '("--no-create" "--no-dereference" "--time=atime" "--time=access"
          "--time=use" "--time=mtime" "--time=modify" "--help" "--version")
      ) ;member
    ) ;define

    (define (long-arg? word)
      (or (option-arg? word "--date")
        (option-arg? word "--reference")
        (option-arg? word "--time")
      ) ;or
    ) ;define

    (define (short-no-arg-letter? ch)
      (member (string ch) '("a" "c" "f" "h" "m"))
    ) ;define

    (define (short-arg-letter? ch)
      (member (string ch) '("d" "r" "t"))
    ) ;define

    (define (finish operands no-dereference? help?)
      (list (cons 'operands (reverse operands))
        (cons 'no-dereference? no-dereference?)
        (cons 'help? help?)
      ) ;list
    ) ;define

    ;; 取值选项的值被丢弃：它既不是写目标，也不限制读取来源（-r 参考文件只是
    ;; 读取时间戳）。动态值以 #f 占位时只跳过该值，不产生写权限。
    (define (consume-arg-value rest val)
      (if (pair? rest) (values val (cdr rest)) (values val '()))
    ) ;define

    (define (parse-short-cluster arg rest operands no-dereference? help?)
      (let ((letters (string-remove-prefix arg "-")))
        (if (string=? letters "")
          (parse-loop rest operands no-dereference? help?)
          (let* ((head (string-ref letters 0))
                  (tail (substring letters 1 (string-length letters)))
                 ) ;let*
            (cond
             ((short-no-arg-letter? head)
              (let ((next-no-deref
                      (or no-dereference? (char=? head #\h))
                    ) ;next-no-deref
                ) ;let
                (if (string=? tail "")
                  (parse-loop rest operands next-no-deref help?)
                  (parse-short-cluster (string-append "-" tail)
                    rest
                    operands
                    next-no-deref
                    help?
                  ) ;parse-short-cluster
                ) ;if
              ) ;let
             ) ;
             ((short-arg-letter? head)
              (if (string=? tail "")
                (let-values (((val r) (consume-arg-value rest #f)))
                  (parse-loop r operands no-dereference? help?)
                ) ;let-values
                (parse-loop rest operands no-dereference? help?)
              ) ;if
             ) ;
             (else (analysis-error "unsupported touch short option"))
            ) ;cond
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

    (define (parse-loop args operands no-dereference? help?)
      (cond ((null? args) (finish operands no-dereference? help?))
            ((not (string? (car args)))
             (parse-loop (cdr args)
               (cons (car args) operands)
               no-dereference?
               help?
             ) ;parse-loop
            ) ;
            ((string=? (car args) "--")
             (finish (append (reverse (cdr args)) operands) no-dereference? help?)
            ) ;
            ((string=? (car args) "--help")
             (finish operands no-dereference? #t)
            ) ;
            ((string=? (car args) "--version")
             (finish operands no-dereference? #t)
            ) ;
            ((long-no-arg? (car args))
             (let ((next-no-deref
                     (or no-dereference?
                       (string-starts? (car args) "--no-dereference")
                     ) ;or
                   ) ;next-no-deref
                 ) ;let
               (parse-loop (cdr args) operands next-no-deref help?)
             ) ;let
            ) ;
            ((long-arg? (car args))
             (if (string-contains? (car args) "=")
               (parse-loop (cdr args) operands no-dereference? help?)
               (let-values (((val r) (consume-arg-value (cdr args) #f)))
                 (parse-loop r operands no-dereference? help?)
               ) ;let-values
             ) ;if
            ) ;
            ((string=? (car args) "-")
             (parse-loop (cdr args) operands no-dereference? help?)
            ) ;
            ((string-starts? (car args) "-")
             (parse-short-cluster (car args)
               (cdr args)
               operands
               no-dereference?
               help?
             ) ;parse-short-cluster
            ) ;
            (else (parse-loop (cdr args)
                    (cons (car args) operands)
                    no-dereference?
                    help?
                  ) ;parse-loop
            ) ;else
      ) ;cond
    ) ;define

    (define (parse-touch argv)
      (parse-loop argv '() #f #f)
    ) ;define

    (define (touch-operands parsed)
      (or (assoc-ref 'operands parsed) '())
    ) ;define

    (define (touch-no-dereference? parsed)
      (assoc-ref 'no-dereference? parsed)
    ) ;define

    (define (touch-help? parsed)
      (assoc-ref 'help? parsed)
    ) ;define

    ;; touch 对每个操作数修改时间戳，不存在时创建空文件（除非 -c / -h 抑制
    ;; 创建）。无论是否新建，操作数本身都是写目标。默认形式跟随最终符号链接
    ;; （entry?=#f：按写穿透路径解析，物理解析链接指向）；-h 只改链接本身
    ;; （entry?=#t：按目录项词法路径裁决，不跟随最终符号链接）。
    ;; -r 参考文件只是读取来源，不在此产生写权限，也不限制其位置。
    (define (touch-permissions parsed)
      (if (touch-help? parsed)
        '()
        (let ((operands (touch-operands parsed))
              (entry? (touch-no-dereference? parsed))
             ) ;
          (if (null? operands)
            (list (write-permission 'unknown-write-target entry?))
            (map
              (lambda (o)
                (write-permission (if (string? o) o 'unknown-write-target) entry?)
              ) ;lambda
              operands
            ) ;map
          ) ;if
        ) ;let
      ) ;if
    ) ;define

  ) ;begin
) ;define-library
