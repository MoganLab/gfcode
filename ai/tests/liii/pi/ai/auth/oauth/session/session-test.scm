;; %session-key
;; 请求前获取凭据，必要时在刷新锁内重读并续期。
;;
;; 语法
;; ----
;; (%session-key store provider env dir [notify rejected expected remove-invalid?])
;; 参数
;; ----
;; store 为会话存储，provider 为供应商，env 和 dir 指定环境与配置目录。
;; notify 在解锁后调用，rejected 为被拒绝的访问值，expected 限定 Kimi 快照；
;; remove-invalid? 控制 Go 强刷失败时是否移除已撤销凭据。
;; 返回值
;; ----
;; 返回当前请求的访问值，站点不符返回 #f。锁内重读复用其他请求的更新时不通知。
(import (scheme base)
  (liii check)
  (liii tempfile)
  (liii path)
  (liii pi ai auth)
  (liii pi ai auth oauth session)
  (liii pi ai auth oauth site)
  (liii pi ai auth oauth refresh)
  (liii pi ai auth oauth store)
) ;import
(check-set-mode! 'report-failed)

(with-temp-dir
  (lambda (dir)
    (define p "gfcode-go-cn")
    (define site (pi-oauth-site dir))
    (define notices 0)
    (define (notify key)
      (set! notices (+ notices 1))
    ) ;define
    (define (save key region)
      (pi-save-auth-oauth! p key "fixture" 9999999999999 region dir)
    ) ;define
    (save "first" site)
    (let ((store (%session-store #f '() dir)))
      (check (eq? store (%session-store store '() dir)) => #t)
      (check (%session-key store p '() dir notify) => "first")
      (save "second" site)
      (check (%session-key store p '() dir notify "first") => "second")
      (check notices => 0)
      (check
        (%refresh-for-request p
          store
          dir
          (lambda args #t)
          (lambda (disk)
            (check-true (path-exists? (path-join dir ".oauth-refresh-lock")))
            "second"
          ) ;lambda
          (lambda (key)
            (check-false (path-exists? (path-join dir ".oauth-refresh-lock")))
            (notify key)
          ) ;lambda
          "second"
        ) ;%refresh-for-request
        =>
        "second"
      ) ;check
      (check notices => 1)
      (save "foreign" "https://example.invalid")
      (check-false (%session-key (%session-store #f '() dir) p '() dir notify))
    ) ;let
  ) ;lambda
) ;with-temp-dir

(check-report)
