;; kind-of
;; 读取目录上下文使用的凭据类型。
;;
;; 语法
;; ----
;; (kind-of ctx)
;; 参数
;; ----
;; ctx 为目录请求上下文。
;; 返回值
;; ----
;; 返回 oauth 或 api-key 符号。
(import (scheme base) (liii check) (liii pi code config catalog credentials))
(check-set-mode! 'report-failed)
(for-each
  (lambda (kind) (check (kind-of (%context kind #f #f #f)) => kind))
  '(api-key oauth)
) ;for-each

(check-report)
