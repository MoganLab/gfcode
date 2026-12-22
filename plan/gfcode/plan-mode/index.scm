(define-library (gfcode plan-mode index)
  (export extension)
  (import (scheme base)
    (liii error)
    (liii pi code core extensions)
    (liii pi code cli args query)
    (liii pi code config)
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
            "With --plan, skip the plan review and decision menu and execute the plan automatically"
            :key 'auto
          ) ;make-extension-flag-def
        ) ;register-flag!
        (register-flag! api
          (make-extension-flag-def "--no-autoplan"
            "Do not auto-plan a new TUI session; start in normal chat mode"
            :key 'no-autoplan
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
                  (no-autoplan (pi-args-ref parsed 'no-autoplan))
                  (plan-path (pi-args-ref parsed 'plan-path))
                 ) ;
              (when (and auto (not plan))
                (error 'pi-arg-error "--auto requires --plan")
              ) ;when
              (when (and no-autoplan plan)
                (error 'pi-arg-error "--plan and --no-autoplan are mutually exclusive")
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
              (let ((plan (pi-args-ref parsed 'plan))
                    (no-autoplan (pi-args-ref parsed 'no-autoplan))
                    (plan-path (pi-args-ref parsed 'plan-path))
                    (tui? (pi-cfg-ref cfg 'tui?))
                   ) ;
                (set! path plan-path)
                (cond
                  ;; --plan：手动规划，--auto 叠加为自动
                  (plan (set! flag #t) (set! auto (pi-args-ref parsed 'auto)))
                  ;; --no-autoplan：不进入规划态
                  (no-autoplan (set! flag #f) (set! auto #f))
                  ;; 新建 TUI 会话默认自动规划
                  ((and tui?
                     (not (pi-args-ref parsed 'continue))
                     (not (pi-args-ref parsed 'resume))
                     (not (pi-args-ref parsed 'session-file))
                   ) ;and
                   (set! flag #t)
                   (set! auto #t)
                  ) ;
                  (else (set! flag #f) (set! auto #f))
                ) ;cond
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
          "Toggle planning mode, switch between plan and autoplan, or quit it; --auto enters autoplan, --quit exits; any positional text becomes the first message"
          'toggle
        ) ;command
        (command "todos" "Show plan steps" 'todos)
        "plan-mode-loaded"
      ) ;let
    ) ;define
  ) ;begin
) ;define-library
