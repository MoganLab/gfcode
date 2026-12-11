;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; auth.json 的读取与原子写原语（tmp 文件 + rename + chmod 0600），
;; 供 (liii pi ai auth) 的 api_key 与 oauth 两条持久化路径共用。
(define-library (liii pi ai auth storage)
  (import (scheme base)
    (liii string)
    (liii tempfile)
    (liii time)
    (liii path)
    (liii json)
    (liii list)
    (liii error)
    (liii os)
  ) ;import
  (export %auth-update! %auth-replace! %atomic-rename! pi-auth-read-json
    pi-auth-dir-path pi-auth-replace-entry pi-auth-write-json!
    pi-auth-normalize-provider pi-auth-normalize-secret
  ) ;export
  (begin

    (define %atomic-rename! g_rename)
    (define %auth-replace! (make-parameter %atomic-rename!))
    (define (pi-auth-read-json filepath)
      (and (path-exists? (path filepath))
        (catch #t
          (lambda () (string->json (path-read-text (path filepath))))
          (lambda args #f)
        ) ;catch
      ) ;and
    ) ;define

    ;; 配置目录：显式传入优先，缺省 ~/.gf/agent
    (define (pi-auth-dir-path opt-config-dir)
      (path (if (and (pair? opt-config-dir) (car opt-config-dir))
              (car opt-config-dir)
              (path-join (path-home) ".gf" "agent")
            ) ;if
      ) ;path
    ) ;define

    ;; 替换（或追加）某 provider 的 auth.json 条目，其余条目原样保留
    (define (pi-auth-replace-entry alist p-str entry-fields)
      (let ((filtered
              (filter
                (lambda (entry)
                  (not
                    (string=? (if (symbol? (car entry)) (symbol->string (car entry)) (car entry))
                      p-str
                    ) ;string=?
                  ) ;not
                ) ;lambda
                alist
              ) ;filter
            ) ;filtered
           ) ;
        (append filtered (list (cons p-str entry-fields)))
      ) ;let
    ) ;define

    ;; 原子写 auth.json：tmp 文件 + rename + chmod 0600
    (define (pi-auth-write-json! dir-path updated)
      (let* ((auth-file (path-join dir-path "auth.json"))
             (auth-file-str (path->string auth-file))
             (json-str (string-append (json->string updated :indent 2) "\n"))
            ) ;
        (unless (path-exists? dir-path)
          (path-mkdir dir-path :parents #t :exist-ok #t)
        ) ;unless
        (with-temp-file
          (lambda (tmp)
            (unless (os-windows?)
              (g_chmod tmp 384)
            ) ;unless
            (path-write-text tmp json-str)
            (unless ((%auth-replace!) tmp auth-file-str)
              (error "Cannot replace auth.json")
            ) ;unless
          ) ;lambda
          ".gf-auth-"
          ".tmp"
          (path->string dir-path)
        ) ;with-temp-file
        auth-file-str
      ) ;let*
    ) ;define

    ;; Serialize read/modify/replace across login, refresh and revocation.
    (define (%auth-update! dir update)
      (path-mkdir dir :parents #t :exist-ok #t)
      (let ((lock (path->string (path-join dir ".auth-update-lock")))
            (file (path-join dir "auth.json"))
           ) ;
        (let loop
          ((n 500))
          (cond
           ((catch #t (lambda () (mkdir lock)) (lambda args #f))
            (dynamic-wind (lambda () #f)
              (lambda ()
                (let ((old (if (path-exists? file) (string->json (path-read-text file)) '())))
                  (pi-auth-write-json! dir (update old))
                ) ;let
              ) ;lambda
              (lambda () (rmdir lock))
            ) ;dynamic-wind
           ) ;
           ((zero? n) (error "Credential file busy"))
           (else (sleep 0.02) (loop (- n 1)))
          ) ;cond
        ) ;let
      ) ;let
    ) ;define
    (define (%normalize-non-empty who field value)
      (if (not (string? value))
        (type-error (string-append who ": " field " must be a string"))
        (let ((trimmed (string-trim-both value)))
          (if (string-null? trimmed)
            (value-error (string-append who ": " field " cannot be empty"))
            trimmed
          ) ;if
        ) ;let
      ) ;if
    ) ;define

    (define (pi-auth-normalize-provider who provider)
      (cond ((string? provider) (%normalize-non-empty who "provider" provider))
            ((symbol? provider)
             (%normalize-non-empty who "provider" (symbol->string provider))
            ) ;
            (else (type-error (string-append who ": provider must be a string or symbol")))
      ) ;cond
    ) ;define

    (define (pi-auth-normalize-secret who field value)
      (%normalize-non-empty who field value)
    ) ;define

  ) ;begin
) ;define-library
