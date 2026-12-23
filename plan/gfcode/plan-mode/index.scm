(define-library (gfcode plan-mode index)
  (export extension)
  (import (scheme base)
    (liii error)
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
            "Start in read-only plan mode; any positional text becomes the first message"
            :key 'plan
          ) ;make-extension-flag-def
        ) ;register-flag!
        (register-flag! api
          (make-extension-flag-def "--auto"
            "With --plan, execute the plan automatically; with --review, auto-fix CRITICAL and HIGH findings"
            :key 'auto
          ) ;make-extension-flag-def
        ) ;register-flag!
        (register-validator! api
          (lambda (parsed . ignored)
            (let ((plan (pi-args-ref parsed 'plan))
                  (auto (pi-args-ref parsed 'auto))
                  (code-review (pi-args-ref parsed 'code-review))
                 ) ;
              (when (and auto (not (or plan code-review)))
                (error 'pi-arg-error "--auto requires --plan or --review")
              ) ;when
              (when (and plan code-review)
                (error 'pi-arg-error "--plan and --review cannot be used together")
              ) ;when
            ) ;let
          ) ;lambda
        ) ;register-validator!
        (register-config-augmenter! api
          (lambda (cfg parsed)
            (when parsed
              (let ((plan (pi-args-ref parsed 'plan)))
                (set! flag plan)
                (set! auto (pi-args-ref parsed 'auto))
              ) ;let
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
          "Toggle planning mode, switch between plan and autoplan, or quit it; --auto enters autoplan, --quit exits, --do previews the saved plan; any positional text becomes the first message"
          'toggle
        ) ;command
        (command "todos" "Show plan steps" 'todos)
        "plan-mode-loaded"
      ) ;let
    ) ;define
  ) ;begin
) ;define-library
