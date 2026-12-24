;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; 用户配置目录的模型目录装配：
;;   provider 集与顺序 = models/providers.json 白名单（缺失时全部内置 provider，字典序）
;;   provider 层字段    = models/<provider>.json
;;   模型条目           = models/<provider>/<model>.json > 内置目录（字段级）
;;
;; 输出 catalog 结构与 models-store 兼容：
;;   ((provider-name ("name" . ..) ("baseUrl" . ..) ("api" . ..)
;;                   ("httpProxy" . ..) ("models" m1 m2 ...)) ...)
(define-library (liii pi code config user-catalog)
  (import (scheme base)
    (liii base)
    (liii list)
    (liii string)
    (liii sort)
    (liii pi ai models defaults)
    (only (liii pi ai auth whitelist) pi-auth-builtin-provider-ids)
    (liii pi ai providers registry)
    (liii pi ai config settings)
    (liii pi code all-in-one provider)
    (liii pi code config user-fs)
    (liii pi code config user-providers)
    (liii pi code config user-models)
    (liii pi code config json-write)
  ) ;import
  (export pi-build-user-catalog pi-build-config-catalog pi-user-provider-config
    pi-load-providers-whitelist pi-resolve-default-target
    pi-auto-activate-default-model! pi-user-model-exists?
  ) ;export
  (begin

    (define (%provider-name p-entry p-id)
      (or (and p-entry (pi-provider-entry-name p-entry)) p-id)
    ) ;define

    (define (%builtin-field p-id key)
      (let* ((record (pi-provider-record p-id)) (pair (and record (assq key record))))
        (and pair (cdr pair))
      ) ;let*
    ) ;define

    (define (%provider-base-url p-entry p-id)
      (or (and p-entry (pi-provider-entry-base-url p-entry))
        (%builtin-field p-id 'baseUrl)
      ) ;or
    ) ;define

    (define (%provider-api p-entry p-id)
      (if (equal? p-id "all-in-one")
        "all-in-one"
        (let* ((configured (and p-entry (pi-provider-entry-api p-entry)))
               (raw (if (string? configured) configured (%builtin-field p-id 'api)))
              ) ;
          (and raw (pi-user-normalize-api raw))
        ) ;let*
      ) ;if
    ) ;define

    (define (%provider-http-proxy p-entry)
      (let ((proxy (and p-entry (pi-provider-entry-http-proxy p-entry))))
        (if
          (and (string? proxy) (not (string-null? (string-trim-both proxy))))
          (list (cons "httpProxy" proxy))
          '()
        ) ;if
      ) ;let
    ) ;define

    (define (%provider-entry config-dir p-id)
      (let* ((p-entry (pi-load-provider-entry config-dir p-id))
             (inherit? (not (equal? p-id "gfcode-go-cn")))
             (base-url (and inherit? (%provider-base-url p-entry p-id)))
             (api (and inherit? (%provider-api p-entry p-id)))
             (models (pi-user-provider-models config-dir p-id p-entry))
            ) ;
        (cons p-id
          (append (list (cons "name" (%provider-name p-entry p-id)))
            (if base-url (list (cons "baseUrl" base-url)) '())
            (if api (list (cons "api" api)) '())
            (%provider-http-proxy p-entry)
            (list (cons "models" models))
          ) ;append
        ) ;cons
      ) ;let*
    ) ;define

    (define (%provider-ids config-dir)
      (let ((ids (or (pi-load-providers-whitelist config-dir) (pi-auth-builtin-provider-ids))
            ) ;ids
           ) ;
        (if (and (all-in-one-provider-available? config-dir)
              (not (member "all-in-one" ids))
            ) ;and
          (append ids (list "all-in-one"))
          ids
        ) ;if
      ) ;let
    ) ;define

    (define (%config-entry config-dir p-id enabled?)
      (let* ((p-entry (pi-load-provider-entry config-dir p-id))
             (base-url (%provider-base-url p-entry p-id))
             (api (%provider-api p-entry p-id))
            ) ;
        (cons p-id
          (append (list (cons "name" (%provider-name p-entry p-id)))
            (if base-url (list (cons "baseUrl" base-url)) '())
            (if api (list (cons "api" api)) '())
            (%provider-http-proxy p-entry)
            (list (cons "enabled" (and enabled? #t)))
            (list (cons "models" (pi-user-provider-model-list config-dir p-id p-entry)))
          ) ;append
        ) ;cons
      ) ;let*
    ) ;define

    (define (%disabled-provider-ids config-dir whitelist)
      (let* ((candidates
               (filter (lambda (p) (not (member p whitelist)))
                 (cons "all-in-one" PI_SUPPORTED_PROVIDERS)
               ) ;filter
             ) ;candidates
            ) ;
        (list-sort string<? candidates)
      ) ;let*
    ) ;define

    (define (pi-build-config-catalog config-dir)
      (let* ((raw-whitelist (pi-load-providers-whitelist config-dir))
             (whitelist (or raw-whitelist (%provider-ids config-dir)))
             (enabled (map (lambda (p-id) (%config-entry config-dir p-id #t)) whitelist))
             (disabled (map (lambda (p-id) (%config-entry config-dir p-id #f))
                         (%disabled-provider-ids config-dir whitelist)
                       ) ;map
             ) ;disabled
            ) ;
        (append enabled disabled)
      ) ;let*
    ) ;define

    (define (pi-build-user-catalog config-dir)
      (map (lambda (p-id) (%provider-entry config-dir p-id))
        (%provider-ids config-dir)
      ) ;map
    ) ;define

    (define (pi-user-provider-config catalog p-id)
      (pi-user-dict-ref catalog p-id #f)
    ) ;define

    (define (pi-resolve-default-target settings)
      (let* ((p (pi-settings-default-provider settings))
             (m (pi-settings-default-model settings))
             (slash? (and (string? m) (string-contains? m "/")))
             (parts (if slash? (string-split m "/") '()))
             (first-part (and slash? (pair? parts) (car parts)))
             (first-is-provider? (and first-part
                                   (or (pi-provider-record first-part)
                                     (member first-part PI_SUPPORTED_PROVIDERS)
                                     (equal? first-part "all-in-one")
                                   ) ;or
                                 ) ;and
             ) ;first-is-provider?
             (eff-p (cond (first-is-provider? first-part) (p p) (else PI_DEFAULT_PROVIDER)))
             (eff-m
               (cond ((not m) (pi-provider-default-model eff-p))
                     (first-is-provider? (substring m (+ (string-length first-part) 1) (string-length m))
                     ) ;first-is-provider?
                     ((and p (string-starts? m (string-append p "/")))
                      (substring m (+ (string-length p) 1) (string-length m))
                     ) ;
                     (else m)
               ) ;cond
             ) ;eff-m
            ) ;
        (values eff-p eff-m)
      ) ;let*
    ) ;define

    (define (%provider-models-whitelist config-dir p-id)
      (let ((p-entry (pi-load-provider-entry config-dir p-id)))
        (and p-entry (pi-provider-entry-models p-entry))
      ) ;let
    ) ;define

    (define (%build-activation-writes config-dir p-id m-id)
      (let* ((wl-p (pi-load-providers-whitelist config-dir))
             (need-p? (and wl-p (not (equal? p-id "all-in-one")) (not (member p-id wl-p))))
             (wl-m (if (equal? p-id "all-in-one") #f (%provider-models-whitelist config-dir p-id))
             ) ;wl-m
             (need-m? (and wl-m (not (member m-id wl-m))))
             (p-writes
               (if need-p? (pi-providers-write-writes (append wl-p (list p-id))) '())
             ) ;p-writes
             (m-writes
               (if need-m?
                 (list (pi-provider-file-with-models config-dir p-id (append wl-m (list m-id))))
                 '()
               ) ;if
             ) ;m-writes
            ) ;
        (append p-writes m-writes)
      ) ;let*
    ) ;define

    (define (pi-auto-activate-default-model! config-dir settings)
      (let-values (((p-id m-id) (pi-resolve-default-target settings)))
        (if (not (pi-user-model-exists? config-dir p-id m-id))
          #f
          (let ((writes (%build-activation-writes config-dir p-id m-id)))
            (and (pair? writes) (begin (pi-apply-writes config-dir writes) #t))
          ) ;let
        ) ;if
      ) ;let-values
    ) ;define
  ) ;begin
) ;define-library
