(define-library (gfcode app interactive extension-ui-queue)
  (export extension-ui-queue-add! extension-ui-queue-install!
    extension-ui-queue-drain! extension-ui-queue-dismiss!
    extension-ui-reply-expired-token extension-ui-reply-expired?
    extension-ui-queue-install-request!
    extension-ui-valid-status-payload? extension-ui-valid-selector-payload?
    extension-ui-valid-widget-payload?
  ) ;export
  (import (scheme base)
    (liii list)
    (liii go)
    (liii tui component)
    (gfcode app interactive state)
    (gfcode app interactive extension-ui-state)
    (gfcode app interactive app-view)
  ) ;import
  (begin
    (define extension-ui-queue-key "extension-ui-queue")

    (define (queue app)
      (extension-ui-state-ref (%pi-app-extension-ui app)
        'queue
        extension-ui-queue-key
      ) ;extension-ui-state-ref
    ) ;define

    (define (extension-ui-queue-add! app install answers)
      (let ((pending (or (queue app) '())))
        (extension-ui-state-set! (%pi-app-extension-ui app)
          'queue
          extension-ui-queue-key
          (append pending (list (cons install (lambda () (chan-send! answers #f 0)))))
        ) ;extension-ui-state-set!
      ) ;let
    ) ;define

    (define (extension-ui-queue-install! app install answers)
      (cond ((not (pi-app-active-selector app)) (install))
            ((pi-app-view-active? app) (pi-app-suspend-view! app) (install))
            (else (extension-ui-queue-add! app install answers))
      ) ;cond
    ) ;define

    (define (extension-ui-queue-drain! app)
      (let ((pending (queue app)))
        (when (and (pair? pending) (not (pi-app-active-selector app)))
          (extension-ui-state-set! (%pi-app-extension-ui app)
            'queue
            extension-ui-queue-key
            (cdr pending)
          ) ;extension-ui-state-set!
          ((caar pending))
          (extension-ui-queue-drain! app)
        ) ;when
      ) ;let
    ) ;define

    (define (extension-ui-queue-dismiss! app)
      (let ((pending (queue app)))
        (extension-ui-state-set! (%pi-app-extension-ui app)
          'queue
          extension-ui-queue-key
          #f
        ) ;extension-ui-state-set!
        (for-each (lambda (request) ((cdr request))) (or pending '()))
      ) ;let
    ) ;define

    ;; worker 超时后向其专用回答通道投入此标记，前台处理迟到事件时
    ;; 非阻塞取出并跳过安装，避免遗留拦截输入的僵死对话框。
    (define extension-ui-reply-expired-token 'extension-ui-reply-expired)
    (define (extension-ui-reply-expired? answers)
      (and (chan? answers)
        (eq? (chan-try-recv! answers #f) extension-ui-reply-expired-token)
      ) ;and
    ) ;define

    (define (extension-ui-valid-status-payload? args)
      (and (pair? args) (pair? (cdr args)) (string? (car args))
        (let ((v (cadr args))) (or (not v) (string? v)))))
    (define (extension-ui-valid-selector-payload? args)
      (and (pair? args) (string? (car args)) (pair? (cdr args))
        (or (string? (cadr args)) (list? (cadr args)))))
    (define (extension-ui-valid-widget-payload? title value)
      (and (string? title) (or (not value) (list? value))))

    ;; 统一处理等待型选择器请求：answer 已过期则排空队列并跳过安装，
    ;; 否则按是否有活动选择器走排队或直接安装，安装异常时回告 #f。
    (define (extension-ui-queue-install-request! app install answers)
      (if (extension-ui-reply-expired? answers)
        (extension-ui-queue-drain! app)
        (let ((ok (catch #t
                    (lambda () (extension-ui-queue-install! app install answers) #t)
                    (lambda (tag . args) #f)
                  ) ;catch
              ) ;ok
             ) ;
          (unless ok
            (chan-send! answers #f 1000)
          ) ;unless
        ) ;let
      ) ;if
    ) ;define
  ) ;begin
) ;define-library
