;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi app auth browser-oauth)
  (import (scheme base)
    (liii pi ai auth)
    (liii pi ai auth oauth authorization-code)
    (liii pi code config oauth-site)
    (liii pi ai config credential)
    (liii pi ai time)
  ) ;import
  (export pi-browser-oauth-login)
  (begin
    ;; CLI 和 TUI 可共用此流程：open! 打开授权页，exchange! 换码，save! 保存凭据。
    ;; listener 接收 state 和 verifier，返回授权码、回调地址和清理过程。
    (define (pi-browser-oauth-login config-dir open! listener save! exchange!)
      (let* ((site (pi-oauth-site config-dir))
             (session (pi-oauth-browser-authorization site ""))
             (url (cdr (assoc 'url session)))
             (state (cdr (assoc 'state session)))
             (verifier (cdr (assoc 'verifier session)))
             (callback (call-with-values (lambda () (open! url) (listener state verifier)) list)
             ) ;callback
             (code (car callback))
             (redirect-uri (cadr callback))
             (cleanup! (caddr callback))
            ) ;
        (dynamic-wind (lambda () #f)
          (lambda ()
            (let ((credential (exchange! site code redirect-uri verifier)))
              (save! credential)
              credential
            ) ;let
          ) ;lambda
          cleanup!
        ) ;dynamic-wind
      ) ;let*
    ) ;define
  ) ;begin
) ;define-library
