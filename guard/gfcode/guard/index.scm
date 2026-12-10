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
    (gfcode guard tool-adapter)
  ) ;import
  (export extension)
  (begin

    (define (extension api . opt-context)
      (let ((listeners '()))
        (define (listener-for cwd)
          (let ((cached (assoc cwd listeners)))
            (if cached
              (cdr cached)
              (let ((listener (sh-guard-check-tool-call cwd)))
                (set! listeners (cons (cons cwd listener) listeners))
                listener
              ) ;let
            ) ;if
          ) ;let
        ) ;define

        (define (on-tool-call payload . opt-context)
          (let ((cwd
                  (if (and (pair? opt-context) (extension-context? (car opt-context)))
                    (extension-context-cwd (car opt-context))
                    "."
                  ) ;if
                ) ;cwd
               ) ;
            ((listener-for cwd) payload)
          ) ;let
        ) ;define

        (pi-on! api 'tool_call on-tool-call)
      ) ;let
      "guard-loaded"
    ) ;define

  ) ;begin
) ;define-library
