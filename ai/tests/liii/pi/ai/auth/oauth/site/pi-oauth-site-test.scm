;; pi-oauth-site
;; 仅使用 provider 层的站点地址。
;;
;; 语法
;; ----
;; (pi-oauth-site config-dir)
;;
;; 参数
;; ----
;; config-dir : 配置目录路径。
;;
;; 返回值
;; ----
;; 返回去尾斜杠的 HTTP(S) 地址；缺文件或缺键时返回 https://liiistem.cn。
;; 显式非法地址或损坏的配置文件报 oauth-site-error。

(import (liii check)
  (liii path)
  (liii tempfile)
  (liii json)
  (liii pi ai auth oauth site)
) ;import
(check-set-mode! 'report-failed)
(with-temp-dir
  (lambda (dir)
    (let ((file (path-join dir "models/gfcode-go-cn.json")))
      (path-mkdir (path-join dir "models"))
      (check (pi-oauth-site dir) => "https://liiistem.cn")
      (path-write-text file "{\"models\":[{\"baseUrl\":\"https://example.org\"}]}")
      (check (pi-oauth-site dir) => "https://liiistem.cn")
      (path-write-text file "{\"baseUrl\":null}")
      (check-catch 'oauth-site-error (pi-oauth-site dir))
      (path-write-text file "{")
      (check-catch 'oauth-site-error (pi-oauth-site dir))
      (for-each
        (lambda (s)
          (path-write-text file (json->string (list (cons "baseUrl" s))))
          (check-catch 'oauth-site-error (pi-oauth-site dir))
        ) ;lambda
        '("" "ftp://host" "https:///" "https://me@host" "http://host?"
          "http://host#fragment" "https://host:bad" "https://example.org\\bad")
      ) ;for-each
      (path-write-text file "{\"baseUrl\":\"http://127.0.0.1:8000/site///\"}")
      (check (pi-oauth-site dir) => "http://127.0.0.1:8000/site")
    ) ;let
  ) ;lambda
) ;with-temp-dir

(check-report)
