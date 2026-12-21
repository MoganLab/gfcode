(define-library (gfcode view cli)
  (export main run-view-cli)
  (import (scheme base)
    (scheme process-context)
    (scheme write)
    (only (liii sys) stdin-tty? stdout-tty?)
    (only (liii time) sleep)
    (liii tui alt-screen)
    (liii tui component)
    (liii tui terminal)
    (gfcode view reader)
  ) ;import
  (begin
    ;; 交互式全屏阅读：CLI 自行管理终端事件循环（备用屏 + raw 模式），
    ;; 直到阅读器组件回调 on-finish。退出后恢复光标与终端。
    (define (show-document term content)
      (let* ((screen (make-alt-screen term))
             (done? #f)
             (preview (make-view-reader term content (lambda (result) (set! done? #t))))
            ) ;
        (define (render!)
          (alt-screen-render! screen
            (component-render preview (car (terminal-size term)))
          ) ;alt-screen-render!
        ) ;define
        (dynamic-wind (lambda () (terminal-enter-raw-mode! term))
          (lambda ()
            (terminal-enter-alt-screen! term)
            (terminal-hide-cursor! term)
            (alt-screen-resize-check! screen)
            (render!)
            (let loop
              ()
              (let ((key (terminal-poll-key term)))
                (when key
                  (component-handle-input preview key)
                ) ;when
                (unless done?
                  (if (or (alt-screen-resize-check! screen) key) (render!) (sleep 0.02))
                  (loop)
                ) ;unless
              ) ;let
            ) ;let
          ) ;lambda
          (lambda ()
            (terminal-exit-raw-mode! term)
            (terminal-exit-alt-screen! term)
            (terminal-show-cursor! term)
            (terminal-flush term)
          ) ;lambda
        ) ;dynamic-wind
      ) ;let*
    ) ;define

    (define (fail message status)
      (display (string-append "gf view: " message "\n") *stderr*)
      status
    ) ;define

    (define* (run-view-cli args (terminal #f))
      (let ((parsed (parse-view-args args)))
        (cond ((view-args-help? parsed) (display view-usage-text) (display view-help-text) 0)
              ((view-args-error parsed) (fail (view-args-error parsed) 2))
              (else
                (let* ((content (view-content parsed)) (status (vector-ref content 0)))
                  (cond ((eq? status 'error) (fail (vector-ref content 3) 1))
                        ((eq? status 'no-diff) (display "No diff.\n") 0)
                        ((eq? status 'ok)
                         (if terminal
                           (begin
                             (show-document terminal content)
                             0
                           ) ;begin
                           (begin
                             (view-plain-text content)
                             0
                           ) ;begin
                         ) ;if
                        ) ;
                        (else 0)
                  ) ;cond
                ) ;let*
              ) ;else
        ) ;cond
      ) ;let
    ) ;define*

    (define (main)
      (let* ((raw (cdr (command-line)))
             (args
               (cond
                ((and (pair? raw) (member (car raw) '("view" "view.exe"))) (cdr raw))
                ((and (pair? raw) (equal? (car raw) "run") (pair? (cdr raw))) (cddr raw))
                (else raw)
               ) ;cond
             ) ;args
            ) ;
        (exit (run-view-cli args (and (stdin-tty?) (stdout-tty?) (make-standard-terminal)))
        ) ;exit
      ) ;let*
    ) ;define
  ) ;begin
) ;define-library
