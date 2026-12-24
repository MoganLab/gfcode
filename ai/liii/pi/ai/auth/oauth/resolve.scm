;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; oauth 凭据解析与透明刷新（1402 §5.2）：pi-resolve-provider-key 的
;; oauth 分支。落盘/清除通过注入的 save!/remove! 回调完成，避免与
;; (liii pi ai auth) 循环依赖；gfcode 单进程无需文件锁（对应 pi
;; Models.getAuth() 在 store lock 内 refresh 的简化版）。
(define-library (liii pi ai auth oauth resolve)
  (import (scheme base)
    (scheme write)
    (liii pi ai config credential)
    (liii pi ai auth oauth kimi-coding-oauth)
    (liii pi ai auth oauth authorization-code)
    (liii pi ai time)
    (liii pi ai log)
  ) ;import
  (export pi-find-oauth-credential pi-resolve-oauth-credential-key
    %pi-refresh-oauth-credential! pi-force-refresh-oauth-credential-key
    pi-has-oauth-credential?
  ) ;export
  (begin

    (define (pi-find-oauth-credential target auth-list)
      (and target
        (let loop
          ((xs auth-list))
          (if (null? xs)
            #f
            (let ((item (car xs)))
              (if (and (pi-credential-oauth? item) (equal? (pi-credential-provider item) target))
                item
                (loop (cdr xs))
              ) ;if
            ) ;let
          ) ;if
        ) ;let
      ) ;and
    ) ;define

    (define (%oauth-credential-host cred)
      (or (pi-credential-region cred) KIMI_OAUTH_DEFAULT_HOST)
    ) ;define

    (define (%pi-refresh-oauth-credential! cred opt-env save! remove!)
      (let* ((provider (pi-credential-provider cred))
             (host (%oauth-credential-host cred))
             (site (if (equal? provider "gfcode-go-cn") (pi-credential-region cred) host))
             (refreshed
               (catch #t
                 (lambda ()
                   (if (equal? provider "gfcode-go-cn")
                     (and (string? site) (pi-oauth-code-refresh site (pi-credential-refresh cred)))
                     (kimi-refresh-token host
                       (pi-credential-refresh cred)
                       provider
                       (pi-credential-region cred)
                     ) ;kimi-refresh-token
                   ) ;if
                 ) ;lambda
                 (lambda (tag . info) (cons tag info))
               ) ;catch
             ) ;refreshed
            ) ;
        (cond
         ((pi-credential? refreshed)
          (if (equal? provider "gfcode-go-cn")
            (begin
              (save! refreshed)
              (pi-credential-access refreshed)
            ) ;begin
            (catch #t
              (lambda () (save! refreshed) (pi-credential-access refreshed))
              (lambda args (pi-log-error! "OAuth credential save failed") #f)
            ) ;catch
          ) ;if
         ) ;
         ((and (pair? refreshed)
            (or (eq? (car refreshed) 'kimi-oauth-unauthorized)
              (eq? (car refreshed) 'oauth-invalid-refresh)
            ) ;or
          ) ;and
          (remove! provider)
          (when (eq? (car refreshed) 'oauth-invalid-refresh)
            (pi-log-error! "gfcode-go-cn: refresh credential expired or revoked; please run /login"
            ) ;pi-log-error!
          ) ;when
          #f
         ) ;
         (else #f)
        ) ;cond
      ) ;let*
    ) ;define

    (define (pi-resolve-oauth-credential-key cred opt-env save! remove!)
      (let ((expires (pi-credential-expires cred)))
        (if (> expires (+ (pi-current-time-millis) 60000))
          (pi-credential-access cred)
          (%pi-refresh-oauth-credential! cred opt-env save! remove!)
        ) ;if
      ) ;let
    ) ;define

    (define pi-force-refresh-oauth-credential-key %pi-refresh-oauth-credential!)

    (define (pi-has-oauth-credential? target auth-list)
      (and (pi-find-oauth-credential target auth-list) #t)
    ) ;define

  ) ;begin
) ;define-library
