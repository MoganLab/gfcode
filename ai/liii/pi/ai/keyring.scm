;;
;; Ported from @earendil-works/pi-coding-agent (https://github.com/earendil-works/pi)
;; Original work Copyright (c) 2025 Mario Ortiz Manero / Earendil Works
;; Goldfish Scheme port Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; 通用 API key 钩子接口：核心请求路径只认识 config 中的
;; request-key / rotate-key 过程钩子，密钥池策略由
;; 扩展经 config augmenter 注入，核心不依赖任何具体实现库。

(define-library (liii pi ai keyring)
  (import (scheme base) (liii pi ai config runtime))
  (export pi-request-api-key pi-key-rotation? pi-rotate-api-key!
    pi-oauth-refresh-enabled? pi-refresh-oauth-key!
  ) ;export

  (begin
    (define (pi-request-api-key config)
      (let ((hook (pi-cfg-ref config 'request-key))
            (oauth-hook (pi-cfg-ref config 'request-oauth-key))
           ) ;
        (cond ((procedure? hook) (hook config))
              ((procedure? oauth-hook) (oauth-hook config))
              (else (pi-cfg-ref config 'api-key))
        ) ;cond
      ) ;let
    ) ;define

    (define (pi-key-rotation? config)
      (procedure? (pi-cfg-ref config 'rotate-key))
    ) ;define

    (define* (pi-rotate-api-key! config current-key status (opt-port #f))
      (let ((hook (pi-cfg-ref config 'rotate-key)))
        (cond ((not (procedure? hook)) #f)
              (opt-port (hook config current-key status opt-port))
              (else (hook config current-key status))
        ) ;cond
      ) ;let
    ) ;define*

    (define (pi-oauth-refresh-enabled? config)
      (procedure? (pi-cfg-ref config 'refresh-oauth-key))
    ) ;define

    (define (pi-refresh-oauth-key! config current-key)
      (let ((hook (pi-cfg-ref config 'refresh-oauth-key)))
        (if (procedure? hook) (hook config current-key) #f)
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
