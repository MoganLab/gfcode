;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode guard command git)
  (import (scheme base)
    (liii string)
    (liii path)
    (liii list)
    (gfcode guard types)
  ) ;import
  (export parse-git git-permissions)
  (begin

    (define (write-permission path)
      (make-sh-guard-permission 'write path #f)
    ) ;define

    (define (assoc-ref key alist)
      (let ((e (assq key alist)))
        (if e (cdr e) #f)
      ) ;let
    ) ;define

    ;; ---- parse-git：全局选项剥离与子命令定位 ----

    (define (short-C? arg)
      (and (string-starts? arg "-")
        (not (string-starts? arg "--"))
        (>= (string-length arg) 2)
        (char=? (string-ref arg 1) #\C)
      ) ;and
    ) ;define

    (define (short-c? arg)
      (and (string-starts? arg "-")
        (not (string-starts? arg "--"))
        (>= (string-length arg) 2)
        (char=? (string-ref arg 1) #\c)
      ) ;and
    ) ;define

    (define (long-opt? arg name)
      (or (string=? arg name) (string-starts? arg (string-append name "=")))
    ) ;define

    (define (takes-value? arg)
      (cond ((not (string? arg)) #f)
            ((short-C? arg) #t)
            ((short-c? arg) #t)
            ((and (string-starts? arg "--")
               (or (long-opt? arg "--git-dir")
                 (long-opt? arg "--work-tree")
                 (long-opt? arg "--exec-path")
                 (long-opt? arg "--config-env")
               ) ;or
             ) ;and
             #t
            ) ;
            (else #f)
      ) ;cond
    ) ;define

    (define (attached-value arg)
      (let ((n (string-length arg)))
        (cond
         ((short-C? arg) (let ((s (substring arg 2 n))) (if (string=? s "") #f s)))
         ((short-c? arg) (let ((s (substring arg 2 n))) (if (string=? s "") #f s)))
         (else
           (let ((eq (string-index arg #\=)))
             (if eq (substring arg (+ eq 1) n) #f)
           ) ;let
         ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define (take-value arg rest)
      (let ((attached (attached-value arg)))
        (if attached
          (cons attached rest)
          (if (pair? rest) (cons (car rest) (cdr rest)) (cons #f '()))
        ) ;if
      ) ;let
    ) ;define

    (define (is-git-dir-opt? arg)
      (and (string? arg) (string-starts? arg "--") (long-opt? arg "--git-dir"))
    ) ;define

    (define (is-work-tree-opt? arg)
      (and (string? arg) (string-starts? arg "--") (long-opt? arg "--work-tree"))
    ) ;define

    (define (finish c-dirs git-dir-arg work-tree-arg subcommand args)
      (list (cons 'c-dirs (reverse c-dirs))
        (cons 'git-dir-arg git-dir-arg)
        (cons 'work-tree-arg work-tree-arg)
        (cons 'subcommand subcommand)
        (cons 'args (reverse args))
      ) ;list
    ) ;define

    ;; 处理子命令前的全局选项/子命令首词，返回更新后的累加态。
    (define (handle-pre-subcommand arg rest c-dirs git-dir-arg work-tree-arg sub-args)
      (if (not (string? arg))
        (finish c-dirs git-dir-arg work-tree-arg #f rest)
        (if (takes-value? arg)
          (consume-value-option arg rest c-dirs git-dir-arg work-tree-arg sub-args)
          (if (and (string-starts? arg "--") (not (string-contains? arg "=")))
            (parse-loop rest c-dirs git-dir-arg work-tree-arg #f sub-args)
            (parse-loop rest c-dirs git-dir-arg work-tree-arg arg sub-args)
          ) ;if
        ) ;if
      ) ;if
    ) ;define

    ;; 消费取值型全局选项（-C / -c / --git-dir / --work-tree 等）。
    (define (consume-value-option arg rest c-dirs git-dir-arg work-tree-arg sub-args)
      (let* ((pair (take-value arg rest)) (v (car pair)))
        (parse-loop (cdr pair)
          (if (short-C? arg) (cons v c-dirs) c-dirs)
          (if (is-git-dir-opt? arg) v git-dir-arg)
          (if (is-work-tree-opt? arg) v work-tree-arg)
          #f
          sub-args
        ) ;parse-loop
      ) ;let*
    ) ;define

    (define (parse-loop args c-dirs git-dir-arg work-tree-arg subcommand sub-args)
      (cond ((null? args) (finish c-dirs git-dir-arg work-tree-arg subcommand sub-args))
            ((and (not subcommand) (string? (car args)) (string=? (car args) "--"))
             (if (null? (cdr args))
               (finish c-dirs git-dir-arg work-tree-arg #f '())
               (finish c-dirs git-dir-arg work-tree-arg (cadr args) (cddr args))
             ) ;if
            ) ;
            ((not subcommand)
             (handle-pre-subcommand (car args)
               (cdr args)
               c-dirs
               git-dir-arg
               work-tree-arg
               sub-args
             ) ;handle-pre-subcommand
            ) ;
            (else (parse-loop (cdr args)
                    c-dirs
                    git-dir-arg
                    work-tree-arg
                    subcommand
                    (cons (car args) sub-args)
                  ) ;parse-loop
            ) ;else
      ) ;cond
    ) ;define

    (define (parse-git argv)
      (parse-loop argv '() #f #f #f '())
    ) ;define

    ;; ---- 仓库与工作树定位 ----

    (define (git-c-dirs parsed)
      (or (assoc-ref 'c-dirs parsed) '())
    ) ;define

    (define (git-dir-arg parsed)
      (assoc-ref 'git-dir-arg parsed)
    ) ;define

    (define (work-tree-arg parsed)
      (assoc-ref 'work-tree-arg parsed)
    ) ;define

    (define (git-subcommand parsed)
      (assoc-ref 'subcommand parsed)
    ) ;define

    (define (to-path s)
      (if (path? s) s (path s))
    ) ;define

    (define (resolve-relative s base)
      (let ((p (to-path s)))
        (if (path-absolute? p)
          (path->string (path-resolve p))
          (path->string (path-resolve (path-join (to-path base) p)))
        ) ;if
      ) ;let
    ) ;define

    (define (read-git-dir-file dot-git-path)
      (catch #t
        (lambda ()
          (let* ((text (path-read-text (path->string dot-git-path)))
                 (lines (string-split text "\n"))
                 (line (if (pair? lines) (string-trim-both (car lines)) ""))
                ) ;
            (if (string-starts? line "gitdir:")
              (let ((p (string-trim-both (substring line 7 (string-length line)))))
                (if (string-null? p) #f p)
              ) ;let
              #f
            ) ;if
          ) ;let*
        ) ;lambda
        (lambda args #f)
      ) ;catch
    ) ;define

    (define (git-dir-at dir)
      (let ((dot-git (path-join (to-path dir) ".git")))
        (cond ((path-dir? dot-git) (cons 'dir (path->string dot-git)))
              ((path-file? dot-git)
               (let ((p (read-git-dir-file dot-git)))
                 (and p
                   (let ((resolved (if (path-absolute? (path p)) (path p) (path-join (path-parent dot-git) p))
                         ) ;resolved
                        ) ;
                     (list 'file (path->string (path-parent dot-git)) (path->string resolved))
                   ) ;let
                 ) ;and
               ) ;let
              ) ;
              (else #f)
        ) ;cond
      ) ;let
    ) ;define

    (define (find-git-upward dir)
      (let loop
        ((d dir))
        (or (git-dir-at d)
          (let ((parent (path-parent (to-path d))))
            (if (string=? (path->string parent) (path->string (to-path d)))
              #f
              (loop (path->string parent))
            ) ;if
          ) ;let
        ) ;or
      ) ;let
    ) ;define

    (define (apply-c-dirs dirs cwd)
      (let loop
        ((rest dirs) (base cwd))
        (if (null? rest)
          base
          (let ((d (car rest)))
            (if (string? d) (loop (cdr rest) (resolve-relative d base)) #f)
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    ;; 把 find-git-upward 的 'dir 结果解析为 (work-tree . git-dir)。
    (define (dir-info->located info)
      (let* ((gd (path-resolve (to-path (cdr info)))) (wt (path-parent gd)))
        (cons (path->string wt) (path->string gd))
      ) ;let*
    ) ;define

    ;; 把 find-git-upward 的 'file 结果解析为 (work-tree . git-dir)，work-tree 相对 cwd。
    (define (file-info->located info cwd)
      (let ((wt (cadr info)) (gd (caddr info)))
        (cons (resolve-relative wt cwd) (path->string (path-resolve (to-path gd))))
      ) ;let
    ) ;define

    ;; 从 base 向上查找 .git 并解析为 (work-tree . git-dir)，失败为 (#f . #f)。
    (define (upward-locate base cwd)
      (let ((info (find-git-upward base)))
        (cond ((not info) (cons #f #f))
              ((eq? (car info) 'dir) (dir-info->located info))
              ((eq? (car info) 'file) (file-info->located info cwd))
              (else (cons #f #f))
        ) ;cond
      ) ;let
    ) ;define

    ;; 仅显式 --work-tree：git-dir 取其下 .git（或向上查找）。
    (define (locate-by-work-tree wt-arg cwd)
      (let ((wt (resolve-relative wt-arg cwd)))
        (let ((info (find-git-upward wt)))
          (if (not info)
            (cons #f #f)
            (let ((gd
                    (if (eq? (car info) 'dir)
                      (path-resolve (to-path (cdr info)))
                      (path-resolve (to-path (caddr info)))
                    ) ;if
                  ) ;gd
                 ) ;
              (cons (path->string (path-resolve (to-path wt))) (path->string gd))
            ) ;let
          ) ;if
        ) ;let
      ) ;let
    ) ;define

    ;; 返回 (work-tree . git-dir)，定位失败为 (#f . #f)。
    (define (locate-repo parsed cwd)
      (let ((c-dirs (git-c-dirs parsed))
            (gd-arg (git-dir-arg parsed))
            (wt-arg (work-tree-arg parsed))
           ) ;
        (if
          (any (lambda (d) (not (string? d))) c-dirs)
          (cons #f #f)
          (let ((base (apply-c-dirs c-dirs cwd)))
            (if (not base)
              (cons #f #f)
              (cond
                ;; 显式 --git-dir 与 --work-tree：直接采用指定路径。
                ((and (string? gd-arg) (string? wt-arg))
                 (cons (resolve-relative wt-arg cwd)
                   (path->string (path-resolve (to-path gd-arg)))
                 ) ;cons
                ) ;
                ;; 仅显式 --git-dir：work-tree 取 .git 的父目录。
                ((string? gd-arg)
                 (let* ((gd (path-resolve (to-path gd-arg))) (wt (path-parent gd)))
                   (cons (path->string wt) (path->string gd))
                 ) ;let*
                ) ;
                ;; 仅显式 --work-tree：git-dir 取其下 .git（或向上查找）。
                ((string? wt-arg) (locate-by-work-tree wt-arg cwd))
                ;; 未显式指定：从 -C 后的目录向上查找 .git。
                (else (upward-locate base cwd))
              ) ;cond
            ) ;if
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    ;; ---- git-permissions ----

    (define (work-tree-write? subcommand)
      (and (string? subcommand)
        (or (string=? subcommand "switch") (string=? subcommand "checkout"))
      ) ;and
    ) ;define

    (define (git-permissions parsed cwd)
      (let ((sub (git-subcommand parsed)))
        (cond ((not (string? sub)) (list (write-permission 'unknown-write-target)))
              ((work-tree-write? sub)
               (let ((located (locate-repo parsed cwd)))
                 (if (not (car located))
                   (list (write-permission 'unknown-write-target))
                   (list (write-permission (car located)) (write-permission (cdr located)))
                 ) ;if
               ) ;let
              ) ;
              (else '())
        ) ;cond
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
