;; responses-build-proxy-alist
;; 无代理返回空列表；否则为 HTTP 和 HTTPS 设置同一代理。
;;
;; 语法
;; ----
;; (responses-build-proxy-alist proxy-url)
;;
;; 参数
;; ----
;; proxy-url 是代理地址或 #f。
;;
;; 返回值
;; ----
;; 无代理返回空列表；否则为 HTTP 和 HTTPS 设置同一代理。

(import (scheme base) (liii check) (liii pi ai api openai-responses request))

(check-set-mode! 'report-failed)

(check (responses-build-proxy-alist #f) => '())
(check (responses-build-proxy-alist "http://proxy.test")
  =>
  '(("http" . "http://proxy.test") ("https" . "http://proxy.test"))
) ;check

(check-report)
