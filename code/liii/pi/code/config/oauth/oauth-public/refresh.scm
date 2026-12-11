(define-library (liii pi code config oauth oauth-public refresh)
  (export %refresh! %refresh-for-request)
  (import (scheme base)
    (liii path)
    (liii os)
    (liii time)
    (liii pi ai time)
    (liii pi ai config credential)
    (liii pi ai auth)
    (liii pi ai auth oauth resolve)
    (liii pi ai auth oauth store)
    (liii pi code config oauth oauth-public credential)
  ) ;import
  (begin
    (define* (%refresh! store
               cred
               captured-env
               captured-dir
               exchange
               persist-access?
               (remove-invalid? #t)
             ) ;%refresh!
      ;; resolve 的 opt-env 约定为 (env-alist)，不能直接把 env-alist 传入，
      ;; 否则下游会把首个环境变量 pair 当作完整 alist 交给 assoc。
      ;; save! 更新内存 store 并落盘 refresh/expires；remove! 清内存与盘上条目。
      (let ((next
              (exchange cred
                (if (pair? captured-env) (list captured-env) '())
                (lambda (c)
                  (%persist-refresh! captured-dir c persist-access?)
                  (pi-oauth-store-set! store c)
                ) ;lambda
                (lambda (p)
                  (when remove-invalid?
                    (pi-oauth-store-remove! store p)
                    (pi-remove-auth-provider! p captured-dir)
                  ) ;when
                ) ;lambda
              ) ;exchange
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

    (define (%refresh-for-request provider store dir usable? refresh! notify! rejected-key)
      (let ((renewed #f))
        (define (resolve)
          (let ((disk (pi-find-oauth-credential provider (pi-load-auth dir))))
            (and (usable? disk dir)
              (cond
               ((if rejected-key
                  (not (equal? rejected-key (pi-credential-access disk)))
                  (> (pi-credential-expires disk) (+ (pi-current-time-millis) 60000))
                ) ;if
                (pi-oauth-store-set! store disk)
                (pi-credential-access disk)
               ) ;
               (else (set! renewed (refresh! disk)) renewed)
              ) ;cond
            ) ;and
          ) ;let
        ) ;define
        (let ((key (with-refresh-lock dir resolve)))
          (when (and renewed notify!)
            (catch #t (lambda () (notify! renewed)) (lambda args #f))
          ) ;when
          (if (and key renewed)
            (pi-credential-access (pi-oauth-store-ref store provider))
            key
          ) ;if
        ) ;let
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
