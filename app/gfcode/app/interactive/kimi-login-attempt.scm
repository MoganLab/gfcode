(define-library (gfcode app interactive kimi-login-attempt)
  (export %begin-kimi-attempt! %kimi-oauth-login-worker %cancel-attempt!
    %clear-attempt! %attempt-for
  ) ;export
  (import (scheme base)
    (liii go)
    (liii uuid)
    (liii list)
    (liii error)
    (liii pi ai auth oauth kimi-coding-oauth)
    (liii pi ai config credential)
  ) ;import
  (begin
    (define attempts '())
    (define (%clear-attempt! app)
      (set! attempts (filter (lambda (e) (not (eq? app (car e)))) attempts))
    ) ;define
    (define (%cancel-attempt! app)
      (let ((a (assq app attempts)))
        (when a
          (chan-try-send! (cadddr a) 'cancel)
          (%clear-attempt! app)
        ) ;when
      ) ;let
    ) ;define
    (define (%begin-kimi-attempt! app dir cancel)
      (%cancel-attempt! app)
      (let ((id (uuid4)))
        (set! attempts (cons (list app id dir cancel) attempts))
        id
      ) ;let
    ) ;define
    (define (%attempt-for app ev)
      (let ((a (assq app attempts)))
        (and a (equal? (cadr a) (car (reverse ev))) (cdr a))
      ) ;let
    ) ;define
    ;; 后台 worker：设备授权 → device_code 事件 → 轮询 → done 事件。
    ;; 取消探测：主线程 Esc 时向 cancel-chan 发信号（非阻塞探测）
    (define (%kimi-oauth-login-worker provider cfg-dir oauth-host event-chan
              cancel-chan ticket
            ) ;%kimi-oauth-login-worker
      (define (cancelled?)
        (let ((sig (catch #t (lambda () (chan-try-recv! cancel-chan #f)) (lambda args #f))))
          (and sig (not (eof-object? sig)) #t)
        ) ;let
      ) ;define
      (define (notify! ev)
        (chan-send! event-chan
          (list 'kimi_oauth_device_code
            provider
            (cadr ev)
            (caddr ev)
            (cadddr ev)
            (car (cddddr ev))
            ticket
          ) ;list
          1000
        ) ;chan-send!
      ) ;define
      (let ((result
              (catch #t
                (lambda ()
                  (kimi-oauth-login notify!
                    cancelled?
                    provider
                    (list (cons "KIMI_CODE_OAUTH_HOST" oauth-host))
                  ) ;kimi-oauth-login
                ) ;lambda
                (lambda (tag . info)
                  (list 'error
                    tag
                    (if (and (pair? info) (string? (car info)))
                      (car info)
                      (catch-error->string tag info)
                    ) ;if
                  ) ;list
                ) ;lambda
              ) ;catch
            ) ;result
           ) ;
        (if (and (pair? result) (eq? (car result) 'error))
          (chan-send! event-chan
            (list 'kimi_oauth_done provider #f #f #f #f (cadr result) (caddr result) ticket)
            1000
          ) ;chan-send!
          (chan-send! event-chan
            (list 'kimi_oauth_done
              provider
              (pi-credential-access result)
              (pi-credential-refresh result)
              (pi-credential-expires result)
              (pi-credential-region result)
              #f
              #f
              ticket
            ) ;list
            1000
          ) ;chan-send!
        ) ;if
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
