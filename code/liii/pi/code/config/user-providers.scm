;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; provider 层配置读取：
;;   models/providers.json    provider id 白名单（唯一致命文件）
;;   providers.json           旧位置，兼容保留（models/ 下存在时优先）
;;   models/<provider>.json   provider 层：name/baseUrl/api/httpProxy/models
(define-library (liii pi code config user-providers)
  (import (scheme base)
    (scheme file)
    (liii base)
    (liii error)
    (liii list)
    (liii string)
    (liii path)
    (liii json)
    (liii pi code config user-fs)
    (liii pi code config json-write)
  ) ;import
  (export pi-load-providers-whitelist pi-providers-whitelist-path
    pi-user-provider-file pi-user-normalize-api pi-alist-set-key
    pi-providers-json pi-providers-write-writes pi-provider-file-with-models
    make-pi-provider-entry pi-provider-entry? pi-provider-entry-schema
    pi-provider-entry-name pi-provider-entry-base-url pi-provider-entry-api
    pi-provider-entry-http-proxy pi-provider-entry-models
    pi-provider-entry-headers pi-provider-entry-extras json->pi-provider-entry
    pi-provider-entry->json pi-load-provider-entry
  ) ;export
  (begin

    (define (%whitelist-entry x)
      (if (string? x)
        x
        (error 'type-error "models/providers.json: 元素必须是字符串")
      ) ;if
    ) ;define

    (define (%ensure-unique ids)
      (let loop
        ((seen '()) (rest ids))
        (cond ((null? rest) ids)
              ((member (car rest) seen)
               (error 'value-error
                 (string-append "models/providers.json: 重复 provider id \"" (car rest) "\"")
               ) ;error
              ) ;
              (else (loop (cons (car rest) seen) (cdr rest)))
        ) ;cond
      ) ;let
    ) ;define

    (define (%parse-whitelist data)
      (cond ((not (vector? data))
             (error 'value-error "models/providers.json: 顶层必须是 json array")
            ) ;
            ((zero? (vector-length data)) #f)
            (else (%ensure-unique (map %whitelist-entry (vector->list data))))
      ) ;cond
    ) ;define

    (define (pi-providers-whitelist-path config-dir)
      (let ((primary (pi-user-config-path config-dir "models" "providers.json"))
            (legacy (pi-user-config-path config-dir "providers.json"))
           ) ;
        (cond ((file-exists? primary) primary)
              ((file-exists? legacy) legacy)
              (else #f)
        ) ;cond
      ) ;let
    ) ;define

    (define (pi-load-providers-whitelist config-dir)
      (let* ((path-str (pi-providers-whitelist-path config-dir))
             (data
               (and path-str (string->json (path-read-text (path path-str))))
             ) ;data
            ) ;
        (and data (%parse-whitelist data))
      ) ;let*
    ) ;define

    (define (pi-user-normalize-api api-str)
      (cond ((string=? api-str "anthropic") "anthropic-messages")
            ((string=? api-str "openai") "openai-completions")
            ((string=? api-str "google") "google-generative-ai")
            ((or (string=? api-str "openai-responses") (string=? api-str "responses"))
             "openai-responses"
            ) ;
            (else api-str)
      ) ;cond
    ) ;define

    (define (pi-user-provider-file config-dir p-id)
      (let* ((path-str (pi-user-config-path config-dir "models" (string-append p-id ".json"))
             ) ;path-str
             (exists (file-exists? path-str))
             (data (pi-user-read-json path-str))
            ) ;
        (cond ((pair? data) data)
              (exists (pi-user-warn (string-append path-str ": JSON 解析失败，已忽略该文件")
                      ) ;pi-user-warn
                #f
              ) ;exists
              (else #f)
        ) ;cond
      ) ;let*
    ) ;define

    (define %provider-schema "https://case-lambda.org/agent/provider.schema.json")

    (define*-record-type <pi-provider-entry>
      (make-pi-provider-entry (schema #f)
        (name #f)
        (base-url #f)
        (api #f)
        (http-proxy #f)
        (models #f)
        (extras '())
      ) ;make-pi-provider-entry
      pi-provider-entry?
      (schema pi-provider-entry-schema)
      (name pi-provider-entry-name)
      (base-url pi-provider-entry-base-url)
      (api pi-provider-entry-api)
      (http-proxy pi-provider-entry-http-proxy)
      (models pi-provider-entry-models)
      (extras pi-provider-entry-extras)
    ) ;define*-record-type

    (define (pi-provider-entry-headers p-entry)
      (if (pi-provider-entry? p-entry)
        (let ((pair (assoc "headers" (pi-provider-entry-extras p-entry))))
          (and pair (cdr pair))
        ) ;let
        (pi-user-dict-ref p-entry "headers" #f)
      ) ;if
    ) ;define

    (define (%provider-known-key? k)
      (let ((s (if (symbol? k) (symbol->string k) k)))
        (member s '("$schema" "name" "baseUrl" "api" "httpProxy" "models"))
      ) ;let
    ) ;define

    (define (%provider-extras obj)
      (if (not (pair? obj))
        '()
        (filter
          (lambda (entry) (and (pair? entry) (not (%provider-known-key? (car entry)))))
          obj
        ) ;filter
      ) ;if
    ) ;define

    (define (%provider-models-field raw)
      (cond ((vector? raw) (vector->list raw))
            ((list? raw) raw)
            (else #f)
      ) ;cond
    ) ;define

    (define (json->pi-provider-entry obj)
      (if (pi-provider-entry? obj)
        obj
        (begin
          (unless (or (json-object? obj) (null? obj))
            (type-error "json->pi-provider-entry: expected json object or pi-provider-entry"
              obj
            ) ;type-error
          ) ;unless
          (if (null? obj)
            (make-pi-provider-entry)
            (make-pi-provider-entry (json-ref-string obj "$schema" #f)
              (json-ref-string obj "name" #f)
              (json-ref-string obj "baseUrl" #f)
              (json-ref-string obj "api" #f)
              (json-ref-string obj "httpProxy" #f)
              (if (json-contains-key? obj "models")
                (%provider-models-field (json-ref obj "models"))
                #f
              ) ;if
              (%provider-extras obj)
            ) ;make-pi-provider-entry
          ) ;if
        ) ;begin
      ) ;if
    ) ;define

    (define (pi-provider-entry->json entry)
      (unless (pi-provider-entry? entry)
        (type-error "pi-provider-entry->json: expected pi-provider-entry" entry)
      ) ;unless
      (let ((schema (pi-provider-entry-schema entry))
            (name (pi-provider-entry-name entry))
            (base-url (pi-provider-entry-base-url entry))
            (api (pi-provider-entry-api entry))
            (http-proxy (pi-provider-entry-http-proxy entry))
            (models (pi-provider-entry-models entry))
            (extras (pi-provider-entry-extras entry))
           ) ;
        (append (if (string? schema) (list (cons "$schema" schema)) '())
          (if (string? name) (list (cons "name" name)) '())
          (if (string? base-url) (list (cons "baseUrl" base-url)) '())
          (if (string? api) (list (cons "api" api)) '())
          (if (string? http-proxy) (list (cons "httpProxy" http-proxy)) '())
          (if (list? models) (list (cons "models" (list->vector models))) '())
          (if (pair? extras) extras '())
        ) ;append
      ) ;let
    ) ;define

    (define (pi-load-provider-entry config-dir p-id)
      (let ((data (pi-user-provider-file config-dir p-id)))
        (and data (json->pi-provider-entry data))
      ) ;let
    ) ;define

    (define (pi-alist-set-key alist key value)
      (let loop
        ((rest alist) (acc '()) (seen? #f))
        (cond
         ((null? rest) (reverse (if seen? acc (cons (cons key value) acc))))
         ((equal? (car (car rest)) key) (loop (cdr rest) (cons (cons key value) acc) #t))
         (else (loop (cdr rest) (cons (car rest) acc) seen?))
        ) ;cond
      ) ;let
    ) ;define

    (define (pi-providers-json ids)
      (string-append (pi-config-json-pretty (list->vector ids)) "\n")
    ) ;define

    (define (pi-providers-write-writes ids)
      (list (cons "models/providers.json" (pi-providers-json ids)))
    ) ;define

    (define (pi-provider-file-with-models config-dir p-id ids)
      (let* ((rel (string-append "models/" p-id ".json"))
             (existing (pi-load-provider-entry config-dir p-id))
             (updated (if existing
                        (make-pi-provider-entry (pi-provider-entry-schema existing)
                          (pi-provider-entry-name existing)
                          (pi-provider-entry-base-url existing)
                          (pi-provider-entry-api existing)
                          (pi-provider-entry-http-proxy existing)
                          ids
                          (pi-provider-entry-extras existing)
                        ) ;make-pi-provider-entry
                        (make-pi-provider-entry %provider-schema #f #f #f #f ids '())
                      ) ;if
             ) ;updated
            ) ;
        (cons rel
          (string-append (pi-config-json-pretty (pi-provider-entry->json updated)) "\n")
        ) ;cons
      ) ;let*
    ) ;define

  ) ;begin
) ;define-library
