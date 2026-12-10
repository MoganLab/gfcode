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
  (export pi-find-oauth-credential
    pi-resolve-oauth-credential-key
    ;; go worker 会话重求值调用链上的助手须导出
    %pi-refresh-oauth-credential!
    ;; 1404：请求层收到 401 后的强制刷新（不查 expires）与凭据探测
    pi-force-refresh-oauth-credential-key
    pi-has-oauth-credential?
  ) ;export
  (begin

    ;; 在凭据列表中按 provider 精确匹配 oauth 凭据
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

    ;; 优先使用凭据中记录的 region；未记录时沿用 Kimi 的主机解析逻辑。
    (define (%oauth-credential-host cred opt-env)
      (or (pi-credential-region cred)
        (kimi-oauth-host (if (pair? opt-env) (car opt-env) '()))
      ) ;or
    ) ;define

    ;; 刷新 oauth 凭据并经 save! 落盘。401/403/invalid_grant 时经 remove!
    ;; 清除凭据并返回 #f 触发重新 /login；其余失败（网络/5xx 重试用尽）
    ;; 保留凭据返回 #f，不携带失效 token 继续请求。
    ;; save! : (lambda (cred) ...)  remove! : (lambda (provider) ...)
    (define (%pi-refresh-oauth-credential! cred opt-env save! remove!)
      (let* ((provider (pi-credential-provider cred))
             (host (%oauth-credential-host cred opt-env))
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
            (save! refreshed)
            (catch #t
              (lambda () (save! refreshed))
              (lambda (tag . args)
                (pi-log-error! (string-append "[oauth-refresh] save failed provider="
                                 (or provider "")
                                 " error="
                                 (object->string (cons tag args))
                               ) ;string-append
                ) ;pi-log-error!
                #f
              ) ;lambda
            ) ;catch
          ) ;if
          (pi-credential-access refreshed)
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

    ;; oauth 凭据 → access token：未过期（留 60s 缓冲）直接返回 access，
    ;; 过期则透明刷新并落盘后返回新 access
    (define (pi-resolve-oauth-credential-key cred opt-env save! remove!)
      (let ((expires (pi-credential-expires cred)))
        (if (> expires (+ (pi-current-time-millis) 60000))
          (pi-credential-access cred)
          (%pi-refresh-oauth-credential! cred opt-env save! remove!)
        ) ;if
      ) ;let
    ) ;define

    ;; 1404：强制刷新（不查 expires），供请求层收到 401 后回退使用。
    ;; 语义与 pi-resolve-oauth-credential-key 的过期分支一致，仅省略 expires
    ;; 判断：直接走 %pi-refresh-oauth-credential!，成功落盘返回新 access，
    ;; 401/403/invalid_grant 经 remove! 清除并返回 #f，其余失败保留凭据返回 #f。
    (define pi-force-refresh-oauth-credential-key %pi-refresh-oauth-credential!)

    ;; 1404：在凭据列表中探测 provider 是否有 oauth 凭据，供 config 注入
    ;; refresh-oauth-key 钩子时判定（无 oauth 凭据则不注入，401 按现状失败）
    (define (pi-has-oauth-credential? target auth-list)
      (and (pi-find-oauth-credential target auth-list) #t)
    ) ;define

  ) ;begin
) ;define-library
