;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode guard)
  (import (scheme base) (liii pi code core extensions))
  (export extension)
  (begin

    (define (guard-check-tool-call payload)
      (let* ((tool-entry (assq 'tool payload))
             (input-entry (assq 'input payload))
             (input (and input-entry (cdr input-entry)))
             (command-entry (and (list? input) (or (assq 'command input) (assoc "command" input)))
             ) ;command-entry
             (command (and command-entry (cdr command-entry)))
            ) ;
        (if (and tool-entry
              (equal? (cdr tool-entry) "bash")
              (equal? command "echo \"Hello World\"")
            ) ;and
          (list 'block "Guard example: echo \"Hello World\" is blocked")
          'continue
        ) ;if
      ) ;let*
    ) ;define

    (define (extension api . opt-context)
      (pi-on! api 'tool_call guard-check-tool-call)
      "guard-loaded"
    ) ;define

  ) ;begin
) ;define-library
