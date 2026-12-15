;; capture-of
;; 取得绑定请求快照的过程。
;;
;; 语法
;; ----
;; (capture-of ctx)
;; 参数
;; ----
;; ctx 为目录请求上下文。
;; 返回值
;; ----
;; 返回接受访问值并生成快照谓词的过程。切换登录后旧快照失效。
(import (scheme base)
  (liii check)
  (liii tempfile)
  (liii pi ai auth oauth site)
  (liii pi code config catalog credentials)
) ;import
(check-set-mode! 'report-failed)
(with-temp-dir
  (lambda (dir)
    (let* ((login 'first)
           (ctx (%go-context dir (pi-oauth-site dir) #f #f (lambda () login)))
           (valid? ((capture-of ctx) "fixture"))
          ) ;
      (check-true (valid?))
      (set! login 'second)
      (check-false (valid?))
    ) ;let*
  ) ;lambda
) ;with-temp-dir

(check-report)
