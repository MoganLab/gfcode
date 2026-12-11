;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; OAuth 凭据在独立的内存 store 中维护，请求配置保持副本语义。
;; access token 仅存在于内存（短命，不值得落盘）；refresh token 轮换后
;; 连同 expires 一起写回 auth.json，确保重启后能用新 refresh token 继续刷新。
;; invalid_grant 时同时清除内存与 auth.json 条目（对应原 OAuth2 语义）。
(define-library (liii pi code config oauth-hook)
  (import (scheme base)
    (scheme process-context)
    (liii path)
    (liii os)
    (liii time)
    (liii pi ai log)
    (liii pi code config catalog-commit)
    (liii pi ai auth)
    (liii pi ai config credential)
    (liii pi ai auth oauth resolve)
    (liii pi ai auth oauth site)
    (liii pi ai auth oauth store)
    (liii pi ai config runtime)
    (liii pi ai time)
  ) ;import
  (export pi-make-refresh-oauth-hook pi-sync-oauth-refresh-hook
    pi-make-request-oauth-key-hook pi-oauth-store-for-config
    pi-go-oauth-login-message
  ) ;export
  (begin

    (define (pi-oauth-store-for-config cfg captured-env captured-dir)
      (or (pi-cfg-ref cfg 'oauth-store #f)
        (pi-make-oauth-store (if (pair? captured-env)
                               (pi-load-auth captured-dir captured-env)
                               (pi-load-auth captured-dir)
                             ) ;if
        ) ;pi-make-oauth-store
      ) ;or
    ) ;define

    ;; 刷新成功时把 refresh/expires 落盘（保留盘上旧 access，不写入新 access：
    ;; access 短命不值得持久化，重启后由 request-oauth-key 检测到过期再刷新）。
    ;; 落盘失败仅记日志，不阻断本次请求。
    (define (%persist-refresh! captured-dir new-cred)
      (let* ((dir captured-dir)
             (provider (pi-credential-provider new-cred))
             (disk-cred (pi-find-oauth-credential provider (pi-load-auth dir)))
             (disk-access (if (equal? provider "gfcode-go-cn")
                            (pi-credential-access new-cred)
                            (if disk-cred (pi-credential-access disk-cred) (pi-credential-access new-cred))
                          ) ;if
             ) ;disk-access
            ) ;
        (pi-save-auth-oauth! provider
          disk-access
          (pi-credential-refresh new-cred)
          (pi-credential-expires new-cred)
          (pi-credential-region new-cred)
          dir
        ) ;pi-save-auth-oauth!
      ) ;let*
    ) ;define

    (define (%usable? cred dir)
      (and cred
        (or (not (equal? (pi-credential-provider cred) "gfcode-go-cn"))
          (equal? (pi-credential-region cred) (pi-oauth-site dir))
        ) ;or
      ) ;and
    ) ;define

    ;; Preflight is local; only the request hook consumes a refresh token.
    (define (pi-go-oauth-login-message cfg dir)
      (let* ((store (pi-cfg-ref cfg 'oauth-store))
             (cred (and store (pi-oauth-store-ref store "gfcode-go-cn")))
            ) ;
        (cond ((not cred)
               "No OAuth credentials for gfcode-go-cn. Use /login to sign in with OAuth."
              ) ;
              ((not (%usable? cred dir))
               "OAuth login for gfcode-go-cn does not match the current site. Use /login to sign in again with OAuth."
              ) ;
              ((procedure? (pi-cfg-ref cfg 'request-oauth-key)) #f)
              (else "OAuth is not available for gfcode-go-cn. Use /login to sign in again with OAuth."
              ) ;else
        ) ;cond
      ) ;let*
    ) ;define

    (define* (%refresh! store cred captured-env captured-dir (remove-invalid? #t))
      ;; resolve 的 opt-env 约定为 (env-alist)，不能直接把 env-alist 传入，
      ;; 否则下游会把首个环境变量 pair 当作完整 alist 交给 assoc。
      ;; save! 更新内存 store 并落盘 refresh/expires；remove! 清内存与盘上条目。
      (let ((next
              (pi-force-refresh-oauth-credential-key cred
                (if (pair? captured-env) (list captured-env) '())
                (lambda (c) (%persist-refresh! captured-dir c) (pi-oauth-store-set! store c))
                (lambda (p)
                  (when remove-invalid?
                    (pi-oauth-store-remove! store p)
                    (pi-remove-auth-provider! p captured-dir)
                  ) ;when
                ) ;lambda
              ) ;pi-force-refresh-oauth-credential-key
            ) ;next
           ) ;
        next
      ) ;let
    ) ;define*

    ;; 每次新请求解析 key。配置副本可共享 store，但 store 不依赖配置身份；
    ;; 未过期直接返回 access，过期时透明刷新并替换内存中的完整凭据。
    (define (with-refresh-lock dir thunk)
      (let ((p (path->string (path-join dir ".oauth-refresh-lock"))))
        (let loop
          ((remaining 1500))
          (cond
           ((catch #t (lambda () (mkdir p)) (lambda args #f))
            (dynamic-wind (lambda () #f) thunk (lambda () (rmdir p)))
           ) ;
           ((zero? remaining) (error "OAuth refresh busy; retry later"))
           (else (sleep 0.02) (loop (- remaining 1)))
          ) ;cond
        ) ;let
      ) ;let
    ) ;define

    (define (sync-after-refresh cfg store env dir renewed)
      (define (retry key)
        (let ((c (pi-oauth-store-ref store "gfcode-go-cn")))
          (and (%usable? c dir)
            (equal? key (pi-credential-access c))
            (%refresh! store c env dir #f)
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

    (define (refresh-for-request cfg store env dir notify?)
      (let ((renewed #f))
        (define (resolve)
          (let ((disk (pi-find-oauth-credential "gfcode-go-cn" (pi-load-auth dir))))
            (and (%usable? disk dir)
              (cond
               ((> (pi-credential-expires disk) (+ (pi-current-time-millis) 60000))
                (pi-oauth-store-set! store disk)
                (pi-credential-access disk)
               ) ;
               (else (set! renewed (%refresh! store disk env dir)) renewed)
              ) ;cond
            ) ;and
          ) ;let
        ) ;define
        (let ((key (with-refresh-lock dir resolve)))
          (when (and renewed notify?)
            (catch #t
              (lambda () (sync-after-refresh cfg store env dir renewed))
              (lambda args #f)
            ) ;catch
          ) ;when
          (if (and key renewed)
            (pi-credential-access (pi-oauth-store-ref store "gfcode-go-cn"))
            key
          ) ;if
        ) ;let
      ) ;let
    ) ;define

    (define* (pi-make-request-oauth-key-hook captured-env captured-dir (notify? #t))
      (lambda (cfg)
        (let* ((p (pi-cfg-ref cfg 'provider #f))
               (store (pi-oauth-store-for-config cfg captured-env captured-dir))
               (cred (and p (pi-oauth-store-ref store p)))
              ) ;
          (and (%usable? cred captured-dir)
            (let ((access (pi-credential-access cred)) (expires (pi-credential-expires cred)))
              (if
                (and access expires (> expires (+ (pi-current-time-millis) 60000)))
                access
                (if (equal? p "gfcode-go-cn")
                  (refresh-for-request cfg store captured-env captured-dir notify?)
                  (%refresh! store cred captured-env captured-dir)
                ) ;if
              ) ;if
            ) ;let
          ) ;and
        ) ;let*
      ) ;lambda
    ) ;define*

    ;; 401 后强制刷新：更新内存 store 并把 refresh/expires 落盘；access 仅内存。
    (define (pi-make-refresh-oauth-hook captured-env captured-dir)
      (lambda (cfg current-key)
        (let* ((p (pi-cfg-ref cfg 'provider #f))
               (store (pi-oauth-store-for-config cfg captured-env captured-dir))
               (cred (and p (pi-oauth-store-ref store p)))
              ) ;
          (and (%usable? cred captured-dir)
            (%refresh! store cred captured-env captured-dir)
          ) ;and
        ) ;let*
      ) ;lambda
    ) ;define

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
