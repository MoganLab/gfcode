(define-library (gfcode plan-mode index)
  (export extension)
  (import (scheme base)
    (liii error)
    (liii string)
    (liii pi code core extensions)
    (liii pi code cli args query)
    (gfcode plan-mode lifecycle)
  ) ;import
  (begin
    (define (extension api . ignored)
      (let ((flag #f) (auto #f) (sessions '()))
        (define (session ctx)
          (cdr (assq ctx sessions))
        ) ;define
        (define (command name description event)
          (let ((handler
                  (lambda (args command-ctx)
                   ((session (cdr (assq 'extension-context command-ctx))) event args)
                  ) ;lambda
                ) ;handler
               ) ;
            (for-each (lambda (n)
                        (register-command! api (make-extension-command-def n description handler))
                      ) ;lambda
              (list name (string-append "/" name))
            ) ;for-each
          ) ;let
        ) ;define
        (register-flag! api
          (make-extension-flag-def "--plan"
            "Start in autoplan mode; any positional text becomes the first message"
            :key 'plan
          ) ;make-extension-flag-def
        ) ;register-flag!
        (register-flag! api
          (make-extension-flag-def "--auto"
            "With --plan, enter autoplan (now the default; kept for compatibility)"
            :key 'auto
          ) ;make-extension-flag-def
        ) ;register-flag!
        (register-flag! api
          (make-extension-flag-def "--no-autoplan"
            "With --plan, enter the original manual plan mode (preview and decision menu)"
            :key 'no-autoplan
          ) ;make-extension-flag-def
        ) ;register-flag!
        (register-validator! api
          (lambda (parsed . ignored)
            (let ((plan (pi-args-ref parsed 'plan))
                  (auto (pi-args-ref parsed 'auto))
                  (no-autoplan (pi-args-ref parsed 'no-autoplan))
                 ) ;
              (when (and auto (not plan))
                (error 'pi-arg-error "--auto requires --plan")
              ) ;when
              (when (and no-autoplan (not plan))
                (error 'pi-arg-error "--no-autoplan requires --plan")
              ) ;when
              (when (and auto no-autoplan)
                (error 'pi-arg-error "--auto and --no-autoplan are mutually exclusive")
              ) ;when
            ) ;let
          ) ;lambda
        ) ;register-validator!
        (register-config-augmenter! api
          (lambda (cfg parsed)
            (when parsed
              (set! flag (pi-args-ref parsed 'plan))
              (set! auto
                (and (pi-args-ref parsed 'plan) (not (pi-args-ref parsed 'no-autoplan)))
              ) ;set!
            ) ;when
            cfg
          ) ;lambda
        ) ;register-config-augmenter!
        (pi-on! api
          'session_start
          (lambda (p ctx)
            (set! sessions (cons (cons ctx (make-plan-session ctx flag auto)) sessions))
          ) ;lambda
        ) ;pi-on!
        (for-each
          (lambda (event) (pi-on! api event (lambda (p ctx) ((session ctx) event p))))
          '(before_agent_start agent_start model_select tool_call turn_end
             agent_end)
        ) ;for-each
        (command "plan"
          "Toggle planning mode, switch between plan and autoplan, or quit it; --auto enters autoplan, --quit exits; any positional text becomes the first message"
          'toggle
        ) ;command
        (command "todos" "Show plan steps" 'todos)
        "plan-mode-loaded"
      ) ;let
    ) ;define
  ) ;begin
) ;define-library
