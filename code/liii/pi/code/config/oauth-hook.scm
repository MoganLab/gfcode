;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; OAuth 凭据在独立的内存 store 中维护，请求配置保持副本语义。
;; Go 在落盘成功后才更新 store，解锁后才取目录；其余供应商保留原保存策略。
;; invalid_grant 时同时清除内存与 auth.json 条目（对应原 OAuth2 语义）。
(define-library (liii pi code config oauth-hook)
  (import (scheme base)
    (scheme process-context)
    (liii path)
    (liii pi ai log)
    (liii pi ai auth oauth session)
    (liii pi ai auth oauth gfcode-go-cn)
    (liii pi ai auth oauth kimi-session)
    (liii pi code config model-catalog-sync)
    (liii json)
    (liii pi ai config credential)
    (liii pi ai auth oauth store)
    (liii pi ai config runtime)
  ) ;import
  (export pi-make-refresh-oauth-hook pi-sync-oauth-refresh-hook
    pi-make-request-oauth-key-hook pi-oauth-store-for-config
    pi-go-oauth-login-message
  ) ;export
  (begin

    (define (pi-go-oauth-login-message cfg dir)
      (let* ((store (pi-cfg-ref cfg 'oauth-store))
             (cred (and store (pi-oauth-store-ref store "gfcode-go-cn")))
            ) ;
        (cond ((not cred)
               "No OAuth credentials for gfcode-go-cn. Use /login to sign in with OAuth."
              ) ;
              ((not (%go-usable? cred dir))
               "OAuth login for gfcode-go-cn does not match the current site. Use /login to sign in again with OAuth."
              ) ;
              ((procedure? (pi-cfg-ref cfg 'request-oauth-key)) #f)
              (else "OAuth is not available for gfcode-go-cn. Use /login to sign in again with OAuth."
              ) ;else
        ) ;cond
      ) ;let*
    ) ;define

    (define (pi-oauth-store-for-config cfg env dir)
      (%session-store (pi-cfg-ref cfg 'oauth-store #f) env dir)
    ) ;define
    (define (sync-after-refresh cfg store env dir provider renewed)
      (define (retry key)
        (let ((cred (pi-oauth-store-ref store provider)))
          (and (%go-usable? cred dir)
            (equal? key (pi-credential-access cred))
            (%session-key store provider env dir #f key #f #f)
          ) ;and
        ) ;let
      ) ;define
      (define (synchronize)
        (if (equal? provider "gfcode-go-cn")
          (pi-sync-model-catalog! dir cfg #f (lambda () renewed) retry)
          (let ((entry (%kimi-disk dir)))
            (unless (equal? renewed (json-ref entry "access"))
              (error "Login changed")
            ) ;unless
            (%sync-provider! dir cfg provider 'oauth (%kimi-stamp entry))
          ) ;let
        ) ;if
      ) ;define
      (let* ((notify (pi-cfg-ref cfg 'catalog-updated))
             (msg
               (catch #t
                 (lambda ()
                   (if (cdr (assoc 'failed (synchronize)))
                     "Model catalog partly updated; retry sync"
                     "Model catalog synchronized"
                   ) ;if
                 ) ;lambda
                 (lambda args "Model catalog update failed; retry sync")
               ) ;catch
             ) ;msg
            ) ;
        (cond ((equal? provider "kimi-coding") (when notify (notify dir msg provider)))
              (notify (notify dir msg))
              ((not (equal? msg "Model catalog synchronized")) (pi-log-error! msg))
        ) ;cond
      ) ;let*
    ) ;define
    (define (request cfg env dir notify? rejected)
      (let ((p (pi-cfg-ref cfg 'provider #f))
            (store (pi-oauth-store-for-config cfg env dir))
           ) ;
        (define (updated key)
          (sync-after-refresh cfg store env dir p key)
        ) ;define
        (%session-key store
          p
          env
          dir
          (and notify? (or (not rejected) (equal? p "gfcode-go-cn")) updated)
          rejected
          #f
          (or notify? (not rejected))
        ) ;%session-key
      ) ;let
    ) ;define
    (define* (pi-make-request-oauth-key-hook env dir (notify? #t))
      (lambda (cfg) (request cfg env dir notify? #f))
    ) ;define*
    (define* (pi-make-refresh-oauth-hook env dir (notify? #t))
      (lambda (cfg key) (request cfg env dir notify? key))
    ) ;define*
    ;; 按 cfg 当前 provider 同步 request-oauth-key / refresh-oauth-key。
    ;; 初始无 store 时从 auth.json 初始化；切模复制配置会保留同一 store，
    ;; /login 后 reload 移除旧 store 并重新载入登录后的 auth.json。
    (define (pi-sync-oauth-refresh-hook cfg . opt-env)
      (let* ((env (if (pair? opt-env) (car opt-env) (get-environment-variables)))
             (dir (or (pi-cfg-ref cfg 'config-dir) (pi-cfg-ref cfg 'agent-dir)))
             (dir-str (if (path? dir) (path->string dir) dir))
             (provider (pi-cfg-ref cfg 'provider #f))
             (store (pi-oauth-store-for-config cfg env dir-str))
             (cred (and provider (pi-oauth-store-ref store provider)))
            ) ;
        (pi-cfg-merge cfg
          (list (cons 'oauth-store store)
            (cons 'request-oauth-key
              (if cred (pi-make-request-oauth-key-hook env dir-str) #f)
            ) ;cons
            (cons 'refresh-oauth-key (if cred (pi-make-refresh-oauth-hook env dir-str) #f))
          ) ;list
        ) ;pi-cfg-merge
      ) ;let*
    ) ;define

  ) ;begin
) ;define-library
