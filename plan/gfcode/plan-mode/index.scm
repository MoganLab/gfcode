(define-library (gfcode plan-mode index)
  (export extension)
  (import (scheme base)
    (liii error)
    (liii pi code core extensions)
    (liii pi code cli args query)
    (gfcode plan-mode lifecycle)
  ) ;import
  (begin
    (define (md-suffix? s)
      (let ((n (string-length s)))
        (and (>= n 3) (string=? (substring s (- n 3) n) ".md"))
      ) ;let
    ) ;define
    (define (extension api . ignored)
      (let ((flag #f) (auto #f) (path #f) (sessions '()))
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
        (register-flag! api
          (make-extension-flag-def "--path"
            "With --plan, write the generated plan Markdown to the given .md file"
            :key        'plan-path
            :takes-arg? #t
          ) ;make-extension-flag-def
        ) ;register-flag!
        (register-validator! api
          (lambda (parsed . ignored)
            (let ((plan (pi-args-ref parsed 'plan))
                  (auto (pi-args-ref parsed 'auto))
                  (code-review (pi-args-ref parsed 'code-review))
                  (plan-path (pi-args-ref parsed 'plan-path))
                 ) ;
              (when (and auto (not (or plan code-review)))
                (error 'pi-arg-error "--auto requires --plan or --review")
              ) ;when
              (when (and plan code-review)
                (error 'pi-arg-error "--plan and --review cannot be used together")
              ) ;when
              (when (and plan-path (not plan))
                (error 'pi-arg-error "--path requires --plan")
              ) ;when
              (when
                (and plan-path (or (not (string? plan-path)) (not (md-suffix? plan-path))))
                (error 'pi-arg-error "--path requires a .md file")
              ) ;when
            ) ;let
          ) ;lambda
        ) ;register-validator!
        (register-config-augmenter! api
          (lambda (cfg parsed)
            (when parsed
              (let ((plan (pi-args-ref parsed 'plan)) (plan-path (pi-args-ref parsed 'plan-path)))
                (set! path plan-path)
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
            (set! sessions
              (cons (cons ctx (make-plan-session ctx flag auto path)) sessions)
            ) ;set!
          ) ;lambda
        ) ;pi-on!
        (for-each
          (lambda (event) (pi-on! api event (lambda (p ctx) ((session ctx) event p))))
          '(before_agent_start agent_start model_select tool_call turn_end
             agent_end)
        ) ;for-each
        (command "plan"
          "Toggle planning mode, switch between plan and autoplan, or quit it; --auto enters autoplan, --quit exits, --do previews the saved plan, --path sets output; any positional text becomes the first message"
          'toggle
        ) ;command
        (command "todos" "Show plan steps" 'todos)
        "plan-mode-loaded"
      ) ;let
    ) ;define
  ) ;begin
) ;define-library
