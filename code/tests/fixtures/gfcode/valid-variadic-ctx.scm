;; 合法的变参工厂扩展：(api . opt-context) 形式，加载时应收到 ctx。
(define-library (gfcode valid-variadic-ctx)
  (import (scheme base) (liii pi code core extensions))
  (export extension)
  (begin
    (define (extension api . opt-context)
      (if (and (pair? opt-context)
            (extension-context? (car opt-context))
            (extension-context-session-id (car opt-context))
          ) ;and
        "variadic-ctx-received"
        "variadic-ctx-missing"
      ) ;if
    ) ;define
  ) ;begin
) ;define-library
