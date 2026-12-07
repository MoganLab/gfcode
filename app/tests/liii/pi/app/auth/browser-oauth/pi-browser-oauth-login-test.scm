;; pi-browser-oauth-login
;; 使用 provider 站点构造浏览器授权，并在换码流程结束后调用监听器清理。
;;
;; 语法
;; ----
;; (pi-browser-oauth-login config-dir open! listener save! exchange!)
;;
;; 参数
;; ----
;; config-dir : 配置目录路径，包含 models/gfcode-go-cn.json。
;; open! : 接收授权 URL 的过程。
;; listener : 接收 state、verifier 并返回 code、redirect URI、cleanup! 的过程。
;; save! : 接收并保存 OAuth 凭据的过程。
;; exchange! : 接收 site、code、redirect URI、verifier 并返回凭据的过程。
;;
;; 返回值
;; ----
;; OAuth 凭据；listener、换码或保存失败时传播错误，并始终清理监听资源。

(import (liii check)
  (liii string)
  (liii tempfile)
  (liii path)
  (liii json)
  (liii pi app auth browser-oauth)
  (liii pi ai config credential)
) ;import

(check-set-mode! 'report-failed)

(with-temp-dir
  (lambda (dir)
    (let ((models (path-join dir "models")))
      (path-mkdir models)
      (path-write-text (path-join models "gfcode-go-cn.json")
        (json->string (list (cons "baseUrl" "https://example.org")))
      ) ;path-write-text
      (let ((opened #f) (cleaned #f) (saved #f))
        (let ((credential
                (pi-browser-oauth-login dir
                  (lambda (url) (set! opened url))
                  (lambda (state verifier)
                    (check-true (> (string-length state) 0))
                    (check-true (> (string-length verifier) 0))
                    (values "code" "http://127.0.0.1:1234/callback" (lambda () (set! cleaned #t)))
                  ) ;lambda
                  (lambda (cred) (set! saved cred))
                  (lambda (site code redirect verifier)
                    (check (list site code redirect)
                      =>
                      (list "https://example.org" "code" "http://127.0.0.1:1234/callback")
                    ) ;check
                    (pi-credential "gfcode-go-cn" #f "oauth" "access-token"
                      "refresh-token" 9999999999999
                    ) ;pi-credential
                  ) ;lambda
                ) ;pi-browser-oauth-login
              ) ;credential
             ) ;
          (check-true (string-contains? opened "oauth2-login.html"))
          (check-true cleaned)
          (check-true (pi-credential-oauth? credential))
          (check (pi-credential-provider credential) => "gfcode-go-cn")
          (check (pi-credential-access saved) => "access-token")
        ) ;let
      ) ;let
    ) ;let
  ) ;lambda
) ;with-temp-dir

(check-report)
