;; pi-openai-user-agent
;; 从运行时配置读取 gfcode 版本号并构造 User-Agent，缺失或非法时回退为 gfcode。
;;
;; 语法
;; ----
;; (pi-openai-user-agent config)
;;
;; 参数
;; ----
;; config : <pi-config> | alist | #f
;; 运行时配置，通过 gfcode-version 键携带版本号。
;;
;; 返回值
;; ----
;; string?
;; 版本号为非空字符串时返回 gfcode/加版本号，否则返回 gfcode。

(import (liii check)
  (liii pi ai config runtime)
  (liii pi ai api openai-extra-headers)
) ;import

(check-set-mode! 'report-failed)

(check (pi-openai-user-agent (make-pi-config)) => "gfcode")
(check (pi-openai-user-agent '()) => "gfcode")
(check (pi-openai-user-agent #f) => "gfcode")
(check (pi-openai-user-agent (pi-cfg-set (make-pi-config) 'gfcode-version "2026.12.28")
       ) ;pi-openai-user-agent
  =>
  "gfcode/2026.12.28"
) ;check
(check (pi-openai-user-agent '((gfcode-version . "2027.1.1")))
  =>
  "gfcode/2027.1.1"
) ;check
(for-each
  (lambda (bad)
    (check (pi-openai-user-agent (list (cons 'gfcode-version bad))) => "gfcode")
  ) ;lambda
  (list "" #f 123 'v1)
) ;for-each
(check (pi-openai-user-agent '((gfcode-version . ""))) => "gfcode")

(check-report)
