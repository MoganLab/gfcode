;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode guard command-cp)
  (import (scheme base)
    (srfi srfi-13)
  ) ;import
  (export parse-cp cp-permissions)
  (begin

    (define (write-permission path)
      (list 'write path)
    ) ;define

    (define (starts-with? s prefix)
      (string-prefix? prefix s)
    ) ;define

    (define (option=? s opt)
      (or (string=? s opt)
        (let ((prefix (string-append opt "=")))
          (string-prefix? prefix s)
        ) ;let
      ) ;or
    ) ;define

    ;; 解析状态：target-directory、no-target?、sources（正向累积）。
    ;; 返回带标签关联列表：
    ;;   target-directory : 目标目录字符串或 #f
    ;;   no-target?       : -T 标记，表示末参数不是目录
    ;;   sources          : 源文件列表（自然顺序）
    (define (finish target-directory no-target? sources)
      (list (cons 'target-directory target-directory)
        (cons 'no-target? no-target?)
        (cons 'sources (reverse sources)))
    ) ;define

    (define (parse-loop args target-directory no-target? sources)
      (cond
       ((null? args)
        (finish target-directory no-target? sources)
       ) ;
       ;; 动态参数（#f）：作操作数（源），不当作选项。
       ((not (string? (car args)))
        (parse-loop (cdr args)
          target-directory
          no-target?
          (cons (car args) sources))
       ) ;
       ;; -- 后全为操作数（源），与前向累积的 sources 合并后交 finish 反转。
       ((string=? (car args) "--")
        (finish target-directory
          no-target?
          (append sources (reverse (cdr args))))
       ) ;
       ;; -t DIR / --target-directory=DIR：指定目标目录。
       ((option=? (car args) "-t")
        (if (pair? (cdr args))
          (parse-loop (cddr args)
            (cadr args)
            no-target?
            sources)
          (finish (car sources) no-target? sources)
        ) ;if
       ) ;
       ((starts-with? (car args) "--target-directory=")
        (parse-loop (cdr args)
          (substring (car args) (string-length "--target-directory="))
          no-target?
          sources)
       ) ;
       ;; -T / --no-target-directory：末参数是普通文件而非目录。
       ((or (string=? (car args) "-T")
          (string=? (car args) "--no-target-directory")
          (and (starts-with? (car args) "-")
            (not (starts-with? (car args) "--"))
            (string-contains (substring (car args) 1) "T"))
        ) ;or
        (parse-loop (cdr args)
          target-directory
          #t
          sources)
       ) ;
       ;; 其余以 - 开头的词当作不关心的通用选项跳过（如 -r/-a/-v/-f）。
       ((starts-with? (car args) "-")
        (parse-loop (cdr args)
          target-directory
          no-target?
          sources)
       ) ;
       ;; 非选项词：作源文件。
       (else
        (parse-loop (cdr args)
          target-directory
          no-target?
          (cons (car args) sources))
       ) ;
      ) ;cond
    ) ;define

    ;; 解析 cp 参数。argv 为已静态展开的参数列表，动态参数以 #f 占位。
    ;; 返回关联列表：
    ;;   target-directory : -t/--target-directory 指定的目标目录或 #f
    ;;   no-target?       : -T/--no-target-directory 标记
    ;;   sources          : 源文件列表（自然顺序）
    (define (parse-cp argv)
      (parse-loop argv #f #f '())
    ) ;define

    (define (assoc-ref key alist)
      (let ((e (assq key alist)))
        (if e (cdr e) #f)
      ) ;let
    ) ;define

    (define (cp-target-directory parsed)
      (assoc-ref 'target-directory parsed)
    ) ;define

    (define (cp-no-target? parsed)
      (assoc-ref 'no-target? parsed)
    ) ;define

    (define (cp-sources parsed)
      (or (assoc-ref 'sources parsed) '())
    ) ;define

    ;; 产生写权限请求：只限制复制目的地，不限制源文件读取。
    ;; -t/--target-directory 指定目录时写目标为该目录。
    ;; 否则最后一个源文件是目的地（cp src... dest）。
    ;; -T 时末参数是普通文件目的地。
    ;; 动态目的地标记为 unknown-write-target；无源或仅一个源且无 -t 时，
    ;; 无法确定目的地，标记 unknown-write-target。
    (define (cp-permissions parsed)
      (let ((target-dir (cp-target-directory parsed))
            (no-target? (cp-no-target? parsed))
            (sources (cp-sources parsed))
           ) ;let
        (cond
         ;; -t 指定目录：写目标为该目录。
         ((string? target-dir)
          (list (write-permission target-dir))
         ) ;
         ((null? sources)
          (list (write-permission 'unknown-write-target))
         ) ;
         ;; 只有一个源、无 -t、无 -T：cp SRC 形式缺目的地（错误用法），不可定。
         ((null? (cdr sources))
          (list (write-permission 'unknown-write-target))
         ) ;
         ;; 多源：末参数是目的地（目录或 -T 指定的普通文件）。
         (else
          (let ((dest (car (reverse sources))))
            (list (write-permission
                    (if (string? dest) dest 'unknown-write-target)))
          ) ;let
         ) ;
        ) ;cond
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
