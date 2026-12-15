;; refresh-of
;; 取得目录请求的续期策略。
;;
;; 语法
;; ----
;; (refresh-of ctx)
;; 参数
;; ----
;; ctx 为目录请求上下文。
;; 返回值
;; ----
;; OAuth 返回接受被拒访问值的过程，API Key 返回 #f。
(import (scheme base) (liii check) (liii pi code config catalog credentials))
(check-set-mode! 'report-failed)
(check-false (refresh-of (%context 'api-key #f #f #f)))
(let ((renew (lambda (key) (and (equal? key "first") "second"))))
  (check ((refresh-of (%context 'oauth #f #f renew)) "first") => "second")
) ;let

(check-report)
