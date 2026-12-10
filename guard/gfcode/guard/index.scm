;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; Guard 扩展包入口：gfcode/guard/ 下存在 index.scm 时，扩展发现机制
;; 只把 index.scm 当作入口，同目录其余 .scm 为内部子库，不会被单独加载。

(define-library (gfcode guard index)
  (import (scheme base)
    (liii pi code core extensions)
    (gfcode guard config)
    (gfcode guard overlay)
    (gfcode guard tool-adapter)
  ) ;import
  (export extension)
  (begin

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

        ;; 基础监听器：按 cwd 缓存三层 policy 快照。
        (define (base-listener-for cwd)
          (cached cwd
            (lambda ()
              (sh-guard-check-tool-call-with-policy cwd (sh-guard-load-policy cwd))
            ) ;lambda
          ) ;cached
        ) ;define

        ;; 叠加监听器：按 (cwd . rule-ids) 缓存，临时叠加层开启期间使用。
        (define (overlay-listener-for cwd ids)
          (cached (cons cwd ids)
            (lambda ()
              (sh-guard-check-tool-call-with-policy cwd
                (sh-guard-overlay-policy (sh-guard-load-policy cwd))
              ) ;sh-guard-check-tool-call-with-policy
            ) ;lambda
          ) ;cached
        ) ;define

        (define (on-tool-call payload . opt-context)
          (let ((cwd
                  (if (and (pair? opt-context) (extension-context? (car opt-context)))
                    (extension-context-cwd (car opt-context))
                    "."
                  ) ;if
                ) ;cwd
                (ids (sh-guard-overlay-rule-ids))
               ) ;
            ((if (null? ids) (base-listener-for cwd) (overlay-listener-for cwd ids))
             payload
            ) ;
          ) ;let
        ) ;define

        (pi-on! api 'tool_call on-tool-call)
      ) ;let
      "guard-loaded"
    ) ;define

  ) ;begin
) ;define-library
