;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; Guard 扩展包入口：gfcode/guard/ 下存在 index.scm 时，扩展发现机制
;; 只把 index.scm 当作入口，同目录其余 .scm 为内部子库，不会被单独加载。

(define-library (gfcode guard index)
  (import (scheme base)
    (liii path)
    (liii pi code core extensions)
    (gfcode guard config)
    (gfcode guard overlay)
    (gfcode guard tool-adapter)
  ) ;import
  (export extension)
  (begin

    (define (resolve-add-dirs cwd extra)
      (let ((entry (assoc 'add-dirs extra)))
        (if (and entry (list? (cdr entry)))
          (let loop
            ((rest (cdr entry)) (acc '()))
            (cond ((null? rest) (reverse acc))
                  ((string? (car rest))
                   (loop (cdr rest)
                     (cons
                       (path->string (path-resolve (path-join (path cwd) (car rest))))
                       acc
                     ) ;cons
                   ) ;loop
                  ) ;
                  (else (loop (cdr rest) acc))
            ) ;cond
          ) ;let
          '()
        ) ;if
      ) ;let
    ) ;define

    (define (extension api . opt-context)
      (let ((listeners '()))
        (define (cached key build)
          (let ((entry (assoc key listeners)))
            (if entry
              (cdr entry)
              (let ((value (build)))
                (set! listeners (cons (cons key value) listeners))
                value
              ) ;let
            ) ;if
          ) ;let
        ) ;define

        (define (base-listener-for cwd add-dirs)
          (cached (cons cwd add-dirs)
            (lambda ()
              (sh-guard-check-tool-call-with-policy cwd (sh-guard-load-policy cwd) add-dirs)
            ) ;lambda
          ) ;cached
        ) ;define

        (define (overlay-listener-for cwd add-dirs ids)
          (cached (list cwd add-dirs ids)
            (lambda ()
              (sh-guard-check-tool-call-with-policy cwd
                (sh-guard-overlay-policy (sh-guard-load-policy cwd))
                add-dirs
              ) ;sh-guard-check-tool-call-with-policy
            ) ;lambda
          ) ;cached
        ) ;define

        (define (on-tool-call payload . opt-context)
          (let* ((ctx (and (pair? opt-context)
                        (extension-context? (car opt-context))
                        (car opt-context)
                      ) ;and
                 ) ;ctx
                 (cwd (if ctx (extension-context-cwd ctx) "."))
                 (add-dirs (resolve-add-dirs cwd (if ctx (extension-context-extra ctx) '())))
                 (ids (sh-guard-overlay-rule-ids))
                ) ;
            ((if (null? ids)
               (base-listener-for cwd add-dirs)
               (overlay-listener-for cwd add-dirs ids)
             ) ;if
             payload
            ) ;
          ) ;let*
        ) ;define

        (pi-on! api 'tool_call on-tool-call)
      ) ;let
      "guard-loaded"
    ) ;define

  ) ;begin
) ;define-library
