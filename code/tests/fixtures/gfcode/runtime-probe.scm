(define-library (gfcode runtime-probe)
  (import (scheme base) (liii pi code core extensions))
  (export extension)
  (begin
    (define (extension api)
      (let ((saved #f))
        (define (call ctx key . args)
          (apply (cdr (assq key (extension-context-extra ctx))) args)
        ) ;define
        (register-tool! api
          (make-extension-tool-def
            :name        "probe"
            :description "runtime probe"
            :execute     (lambda args "ok")
          ) ;make-extension-tool-def
        ) ;register-tool!
        (pi-on! api
          'session_start
          (lambda (payload ctx)
            (set! saved (call ctx 'get-active-tools))
            (call ctx 'append-state! "probe" "ready")
            (call ctx 'ui 'notify "ready")
          ) ;lambda
        ) ;pi-on!
        (pi-on! api
          'turn_end
          (lambda (payload ctx)
            (case (cdr (assq 'turn payload))
                  ((0)
                   (call ctx 'set-active-tools! '("read"))
                   (call ctx 'send-message! "probe" "one" #f 'follow-up #f)
                  ) ;
                  ((1)
                   (call ctx 'set-active-tools! saved)
                   (call ctx 'send-message! "probe" "two" #f 'follow-up #f)
                  ) ;
            ) ;case
          ) ;lambda
        ) ;pi-on!
      ) ;let
    ) ;define
  ) ;begin
) ;define-library
