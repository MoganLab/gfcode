;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; bash 模式卡片组件（对齐 pi 的 BashExecutionComponent）：
;; 输入 !cmd 直接经 bash 执行（不发给模型），输出显示在绿色边框卡片内；
;; 折叠时仅显示最后 PI-BASH-PREVIEW-LINES 行，Ctrl+O 全局切换展开/折叠。
(define-library (gfcode app interactive bash)
  (export pi-bash-border-color pi-bash-dim-border-color pi-bash-preview-lines
    make-bash-card bash-card? bash-card-component? bash-card-expanded?
    bash-card-running? bash-card-set-output! bash-card-set-complete!
    bash-card-set-expanded! pi-bash-run-command pi-bash-worker
    pi-bash-send-event! %bash-run-abortable %bash-run-capture
    %bash-worker-run-job
  ) ;export
  (import (scheme base)
    (scheme write)
    (liii string)
    (liii unicode)
    (liii either)
    (liii os)
    (liii go)
    (liii subprocess)
    (liii pi code core tools bash process)
    (liii tui)
    (liii tui component)
    (liii tui mouse)
    (gfcode app interactive common)
    (liii pi code core tools bash)
  ) ;import
  (begin

    (define pi-bash-border-color "\x1b;[38;2;94;178;134m")
    (define pi-bash-dim-border-color "\x1b;[38;2;126;136;142m")
    (define %fg-muted "\x1b;[38;2;157;165;169m")
    (define %fg-error "\x1b;[38;2;234;127;129m")
    (define %fg-key "\x1b;[38;2;126;136;142m")
    (define %bold-green "\x1b;[0;1;38;2;94;178;134m")
    (define %bold-dim "\x1b;[0;1;38;2;126;136;142m")
    (define %ansi-reset "\x1b;[0m")

    (define pi-bash-preview-lines 20)

    (define-record-type <bash-card>
      (%make-bash-card command lines status exit-code expanded? excluded?)
      bash-card?
      (command bash-card-command)
      (lines %bash-card-lines %bash-card-lines-set!)
      (status %bash-card-status %bash-card-status-set!)
      (exit-code %bash-card-exit-code %bash-card-exit-code-set!)
      (expanded? %bash-card-expanded? %bash-card-expanded?-set!)
      (excluded? %bash-card-excluded?)
    ) ;define-record-type

    (define (%border width excluded?)
      (string-append (if excluded? pi-bash-dim-border-color pi-bash-border-color)
        (utf8-make-string width #\─)
        %ansi-reset
      ) ;string-append
    ) ;define

    (define (%color-line prefix text fg width)
      (let ((raw (string-append prefix text)))
        (string-append fg
          (if (> (display-width raw) width) (truncate-to-width raw width) raw)
          %ansi-reset
        ) ;string-append
      ) ;let
    ) ;define

    (define (%status-lines st hidden width)
      (define (muted text)
        (%color-line " " text %fg-muted width)
      ) ;define
      (cond ((eq? (%bash-card-status st) 'running) (list (muted "Running...")))
            (else
              (let ((hint
                      (if (> hidden 0)
                        (if (%bash-card-expanded? st)
                          (muted "(ctrl+o to collapse)")
                          (muted (string-append "... " (number->string hidden) " more lines (ctrl+o to expand)")
                          ) ;muted
                        ) ;if
                        #f
                      ) ;if
                    ) ;hint
                    (exit-line
                      (cond
                       ((eq? (%bash-card-status st) 'error)
                        (%color-line " "
                          (string-append "(exit " (number->string (%bash-card-exit-code st)) ")")
                          %fg-error
                          width
                        ) ;%color-line
                       ) ;
                       ((eq? (%bash-card-status st) 'timeout)
                        (%color-line " " "(timeout)" %fg-error width)
                       ) ;
                       ((eq? (%bash-card-status st) 'aborted)
                        (%color-line " " "(aborted)" %fg-error width)
                       ) ;
                       (else #f)
                      ) ;cond
                    ) ;exit-line
                   ) ;
                (append (if hint (list hint) '()) (if exit-line (list exit-line) '()))
              ) ;let
            ) ;else
      ) ;cond
    ) ;define

    (define (%render st width)
      (if (<= width 0)
        '()
        (let* ((excluded? (%bash-card-excluded? st))
               (header (%color-line " $ "
                         (bash-card-command st)
                         (if excluded? %bold-dim %bold-green)
                         width
                       ) ;%color-line
               ) ;header
               (all-lines (%bash-card-lines st))
               (total (length all-lines))
               (hidden (max 0 (- total pi-bash-preview-lines)))
               (shown (if (or (%bash-card-expanded? st) (<= total pi-bash-preview-lines))
                        all-lines
                        (list-tail all-lines hidden)
                      ) ;if
               ) ;shown
               (out-lines (map (lambda (l) (%color-line " " l %fg-muted width)) shown))
               (status (%status-lines st hidden width))
              ) ;
          (append (list (%border width excluded?) header)
            (if (null? out-lines) '() (cons "" out-lines))
            (if (null? status) '() (if (null? out-lines) status (cons "" status)))
            (list (%border width excluded?) "")
          ) ;append
        ) ;let*
      ) ;if
    ) ;define

    (define (make-bash-card command . opts)
      (let* ((st (%make-bash-card command
                   '()
                   'running
                   #f
                   (%keyword-value :expanded? opts #f)
                   (%keyword-value :excluded? opts #f)
                 ) ;%make-bash-card
             ) ;st
            ) ;
        (let ((card
                (make-component
                  :render (lambda (width) (%render st width))
                  :handle-mouse
                  (lambda (self ev)
                    (if (and (mouse-event-click? ev)
                          (eq? (mouse-event-button ev) 'left)
                          (eq? (%bash-card-status st) 'complete)
                        ) ;and
                      (begin
                        (%bash-card-expanded?-set! st (not (%bash-card-expanded? st)))
                        #t
                      ) ;begin
                      #f
                    ) ;if
                  ) ;lambda
                ) ;make-component
              ) ;card
             ) ;
          (component-data-set! card st)
          card
        ) ;let
      ) ;let*
    ) ;define

    (define (bash-card-set-output! card text)
      (let* ((st (component-data card))
             (no-ansi (strip-ansi text))
             (no-cr (string-replace (string-replace no-ansi "\r\n" "\n") "\r" "\n"))
             (no-tab (string-replace no-cr "\t" "   "))
             (clean (string-trim-right no-tab #\newline))
            ) ;
        (%bash-card-lines-set! st
          (if (string-null? clean) '() (string-split clean "\n"))
        ) ;%bash-card-lines-set!
      ) ;let*
    ) ;define

    (define (bash-card-set-complete! card exit-code)
      (let ((st (component-data card)))
        (%bash-card-exit-code-set! st exit-code)
        (%bash-card-status-set! st
          (cond ((= exit-code 0) 'complete)
                ((= exit-code -1) 'timeout)
                ((= exit-code -2) 'aborted)
                (else 'error)
          ) ;cond
        ) ;%bash-card-status-set!
      ) ;let
    ) ;define

    (define (bash-card-set-expanded! card flag)
      (%bash-card-expanded?-set! (component-data card) flag)
    ) ;define

    (define (bash-card-expanded? card)
      (%bash-card-expanded? (component-data card))
    ) ;define

    (define (bash-card-running? card)
      (eq? (%bash-card-status (component-data card)) 'running)
    ) ;define

    (define (bash-card-component? obj)
      (and (component? obj) (bash-card? (component-data obj)))
    ) ;define

    (define (%bash-run-abortable command timeout check-abort)
      (let* ((text "")
             (ret
               (pi-run-command-chunks (list (pi-find-bash-path) "-c" command)
                 (getcwd)
                 timeout
                 (lambda (chunk)
                   (when (and (string? chunk) (not (string-null? chunk)))
                     (set! text (string-append text chunk))
                   ) ;when
                 ) ;lambda
                 check-abort
               ) ;pi-run-command-chunks
             ) ;ret
             (clean (pi-bash-clean-output text))
            ) ;
        (cond ((eq? ret 'aborted) (values clean -2))
              ((eq? ret #f) (values clean -1))
              (else (values clean ret))
        ) ;cond
      ) ;let*
    ) ;define

    (define (%bash-run-capture command timeout)
      (let ((res (run-either (list (pi-find-bash-path) "-c" command)
                   :cwd     (getcwd)
                   :stdin   'null
                   :stdout  'capture
                   :stderr  'stdout
                   :timeout timeout
                 ) ;run-either
            ) ;res
           ) ;
        (if (either-right? res)
          (values (pi-bash-clean-output (to-right res)) 0)
          (let ((err (to-left res)))
            (values (pi-bash-clean-output (process-error-stdout err))
              (process-error-code err)
            ) ;values
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    (define (pi-bash-run-command command . opts)
      (let ((timeout (%keyword-value :timeout opts 600))
            (check-abort (%keyword-value :check-abort opts #f))
           ) ;
        (when (and check-abort (not (procedure? check-abort)))
          (error 'type-error "pi-bash-run-command: :check-abort must be a procedure")
        ) ;when
        (if check-abort
          (%bash-run-abortable command timeout check-abort)
          (%bash-run-capture command timeout)
        ) ;if
      ) ;let
    ) ;define

    (define (pi-bash-send-event! ch ev)
      (catch #t (lambda () (chan-send! ch ev 2000)) (lambda (t . a) #f))
    ) ;define

    (define (%bash-worker-run-job id command excluded? abort-chan event-chan)
      (catch #t
        (lambda ()
          (let-values (((text code)
                        (pi-bash-run-command command
                          :check-abort
                          (lambda () (chan-try-recv! abort-chan #f))
                        ) ;pi-bash-run-command
                       ) ;
                      ) ;
            (let ((out
                    (if (= code -2)
                      (if (string-null? (string-trim-both text))
                        "Command aborted"
                        (string-append text "\n\nCommand aborted")
                      ) ;if
                      text
                    ) ;if
                  ) ;out
                 ) ;
              (pi-bash-send-event! event-chan
                (list 'bash_complete id command out code (and excluded? #t))
              ) ;pi-bash-send-event!
            ) ;let
          ) ;let-values
        ) ;lambda
        (lambda (t . a)
          (pi-bash-send-event! event-chan
            (list 'bash_complete
              id
              command
              (string-append "bash error: " (object->string t))
              1
              #f
            ) ;list
          ) ;pi-bash-send-event!
        ) ;lambda
      ) ;catch
    ) ;define

    (define (pi-bash-worker bash-jobs-chan event-chan abort-chan)
      (let loop
        ()
        (let ((job (chan-recv! bash-jobs-chan)))
          (when (and job (not (eof-object? job)))
            (let* ((id (car job))
                   (command (cadr job))
                   (excluded? (and (> (length job) 2) (caddr job)))
                  ) ;
              (let drain-loop
                ()
                (when (chan-try-recv! abort-chan #f)
                  (drain-loop)
                ) ;when
              ) ;let
              (%bash-worker-run-job id command excluded? abort-chan event-chan)
              (loop)
            ) ;let*
          ) ;when
        ) ;let
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
