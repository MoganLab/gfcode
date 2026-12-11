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
    (liii pi code config oauth oauth-public credential)
    (liii pi code config oauth oauth-public refresh)
    (liii pi code config oauth gfcode-go-cn)
    (liii pi code config oauth kimi-coding)
    (liii pi code config models-http-list kimi-coding)
    (liii json)
    (liii pi code config catalog-commit)
    (liii pi ai config credential)
    (liii pi ai auth oauth resolve)
    (liii pi ai auth oauth store)
    (liii pi ai config runtime)
    (liii pi ai time)
  ) ;import
  (export pi-make-refresh-oauth-hook pi-sync-oauth-refresh-hook
    pi-make-request-oauth-key-hook pi-oauth-store-for-config
    pi-go-oauth-login-message
  ) ;export
  (begin

    (define (pi-go-oauth-login-message cfg dir)
      (%go-login-message cfg dir)
    ) ;define
    (define (pi-oauth-store-for-config cfg env dir)
      (%store-for-config cfg env dir)
    ) ;define
    (define* (rotate! store cred env dir (remove? #t))
      (%refresh! store
        cred
        env
        dir
        pi-force-refresh-oauth-credential-key
        (equal? "gfcode-go-cn" (pi-credential-provider cred))
        remove?
      ) ;%refresh!
    ) ;define*
    (define (go-key cfg store env dir notify? rejected-key)
      (%refresh-for-request "gfcode-go-cn"
        store
        dir
        %go-usable?
        (lambda (disk) (rotate! store disk env dir (or notify? (not rejected-key))))
        (and notify? (lambda (key) (sync-after-refresh cfg store env dir key)))
        rejected-key
      ) ;%refresh-for-request
    ) ;define
    (define (kimi-key cfg store env dir notify? rejected)
      (define (completed key)
        (let* ((entry (%kimi-disk dir))
               (notify (pi-cfg-ref cfg 'catalog-updated))
               (msg
                 (catch #t
                   (lambda ()
                     (unless (equal? key (json-ref entry "access"))
                       (error "Login changed")
                     ) ;unless
                     (if
                       (cdr (assoc 'failed (%kimi-sync! dir cfg 'oauth (%kimi-stamp entry))))
                       "Model catalog partly updated; retry sync"
                       "Model catalog synchronized"
                     ) ;if
                   ) ;lambda
                   (lambda args "Model catalog update failed; retry sync")
                 ) ;catch
               ) ;msg
              ) ;
          (when notify
            (notify dir msg "kimi-coding")
          ) ;when
        ) ;let*
      ) ;define
      (%kimi-refresh store dir env rejected (and notify? (not rejected) completed) #f)
    ) ;define
    (define (sync-after-refresh cfg store env dir renewed)
      (define (retry key)
        (let ((c (pi-oauth-store-ref store "gfcode-go-cn")))
          (and (%go-usable? c dir)
            (equal? key (pi-credential-access c))
            (go-key cfg store env dir #f key)
          ) ;and
        ) ;let
      ) ;define
      (let* ((notify (pi-cfg-ref cfg 'catalog-updated))
             (msg
               (catch #t
                 (lambda ()
                   (let ((report (%sync-catalog! dir (lambda () renewed) retry #f #f #f)))
                     (if (cdr (assoc 'failed report))
                       "Model catalog partly updated; retry sync"
                       "Model catalog synchronized"
                     ) ;if
                   ) ;let
                 ) ;lambda
                 (lambda args "Model catalog update failed; retry sync")
               ) ;catch
             ) ;msg
            ) ;
        (if notify
          (notify dir msg)
          (unless (equal? msg "Model catalog synchronized")
            (pi-log-error! msg)
          ) ;unless
        ) ;if
      ) ;let*
    ) ;define

    (define* (pi-make-request-oauth-key-hook captured-env captured-dir (notify? #t))
      (lambda (cfg)
        (let* ((p (pi-cfg-ref cfg 'provider #f))
               (store (pi-oauth-store-for-config cfg captured-env captured-dir))
               (cred (and p (pi-oauth-store-ref store p)))
              ) ;
          (and (%go-usable? cred captured-dir)
            (let ((access (pi-credential-access cred)) (expires (pi-credential-expires cred)))
              (if
                (and access expires (> expires (+ (pi-current-time-millis) 60000)))
                access
                (if (equal? p "gfcode-go-cn")
                  (go-key cfg store captured-env captured-dir notify? #f)
                  (if (equal? p "kimi-coding")
                    (kimi-key cfg store captured-env captured-dir notify? #f)
                    (rotate! store cred captured-env captured-dir)
                  ) ;if
                ) ;if
              ) ;if
            ) ;let
          ) ;and
        ) ;let*
      ) ;lambda
    ) ;define*

    ;; 目录内的强刷禁止再通知同步；常规请求的强刷仍通知。
    (define* (pi-make-refresh-oauth-hook captured-env captured-dir (notify? #t))
      (lambda (cfg current-key)
        (let* ((p (pi-cfg-ref cfg 'provider #f))
               (store (pi-oauth-store-for-config cfg captured-env captured-dir))
               (cred (and p (pi-oauth-store-ref store p)))
              ) ;
          (and (%go-usable? cred captured-dir)
            (if (equal? p "gfcode-go-cn")
              (go-key cfg store captured-env captured-dir notify? current-key)
              (if (equal? p "kimi-coding")
                (kimi-key cfg store captured-env captured-dir #f current-key)
                (rotate! store cred captured-env captured-dir)
              ) ;if
            ) ;if
          ) ;and
        ) ;let*
      ) ;lambda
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
