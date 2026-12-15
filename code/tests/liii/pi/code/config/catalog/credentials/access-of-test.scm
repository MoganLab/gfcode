;; access-of
;; 取得请求所用的凭据读取过程。
;;
;; 语法
;; ----
;; (access-of ctx)
;; 参数
;; ----
;; ctx 为目录请求上下文。
;; 返回值
;; ----
;; 返回无参过程，不在取出过程时读取凭据。
(import (scheme base) (liii check) (liii pi code config catalog credentials))
(check-set-mode! 'report-failed)
(let* ((calls 0)
       (read-key (lambda () (set! calls (+ calls 1)) "fixture"))
       (access (access-of (%context 'api-key read-key #f #f)))
      ) ;
  (check calls => 0)
  (check (access) => "fixture")
  (check calls => 1)
) ;let*

(check-report)
