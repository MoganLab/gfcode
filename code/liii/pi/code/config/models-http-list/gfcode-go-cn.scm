(define-library (liii pi code config models-http-list gfcode-go-cn)
  (export %sync-catalog! %go-write!)
  (import (scheme base)
    (scheme file)
    (only (srfi srfi-1) delete-duplicates)
    (liii path stat)
    (liii path)
    (liii list)
    (liii string)
    (liii json)
    (liii os)
    (liii pi ai auth)
    (liii pi ai auth whitelist)
    (liii pi ai config credential)
    (liii pi ai auth oauth resolve)
    (liii pi ai auth oauth site)
    (liii pi code config models-http-list models-public sync)
    (liii pi code config models-http-list models-public writer)
  ) ;import
  (begin
    (define provider "gfcode-go-cn")
    (define (reject msg)
      (error 'catalog-error msg)
    ) ;define
    (define (require! ok)
      (unless ok
        (reject "Invalid model catalog")
      ) ;unless
    ) ;define
    (define (nonempty? s)
      (and (string? s) (> (string-length s) 0))
    ) ;define
    (define (positive-int? x)
      (and (exact-integer? x) (> x 0))
    ) ;define
    (define (field obj key)
      (and (json-contains-key? obj key) (json-ref obj key))
    ) ;define
    (define (optional? obj key pred)
      (or (not (json-contains-key? obj key)) (pred (field obj key)))
    ) ;define
    (define (project obj keys)
      (let ((pairs
              (map (lambda (k) (assoc k obj))
                (filter (lambda (k) (json-contains-key? obj k)) keys)
              ) ;map
            ) ;pairs
           ) ;
        (if (null? pairs) '(()) pairs)
      ) ;let
    ) ;define
    (define (level-map? obj reasoning)
      (and (json-object? obj)
        (every
          (lambda (key)
            (let ((v (json-ref obj key)))
              (and (member key '("off" "minimal" "low" "medium" "high" "xhigh"
                                 "max"))
                (or (json-null? v)
                  (and (nonempty? v) (or (eq? reasoning #t) (equal? key "off")))
                ) ;or
              ) ;and
            ) ;let
          ) ;lambda
          (json-keys obj)
        ) ;every
        (or (eq? reasoning #f)
          (any
            (lambda (key) (and (not (equal? key "off")) (nonempty? (json-ref obj key))))
            (json-keys obj)
          ) ;any
        ) ;or
      ) ;and
    ) ;define
    (define (valid-input? vec)
      (and (vector? vec)
        (member (vector->list vec)
          '(("text") ("image") ("text" "image") ("image" "text"))
        ) ;member
      ) ;and
    ) ;define
    (define (cost obj)
      (let ((keys '("input" "output" "cacheRead" "cacheWrite")))
        (require!
          (and (json-object? obj)
            (every
              (lambda (k) (let ((n (field obj k))) (and (real? n) (>= n 0))))
              keys
            ) ;every
          ) ;and
        ) ;require!
        (project obj keys)
      ) ;let
    ) ;define
    (define (limits obj numbers nested transform)
      (require!
        (and (json-object? obj)
          (every (lambda (k) (optional? obj k positive-int?)) numbers)
        ) ;and
      ) ;require!
      (let ((result (project obj numbers)))
        (if (and nested (json-contains-key? obj nested))
          (cons (cons nested (transform (field obj nested)))
            (if (null? (json-keys result)) '() result)
          ) ;cons
          result
        ) ;if
      ) ;let
    ) ;define
    (define (resize obj)
      (require!
        (optional? obj "jpegQuality" (lambda (n) (and (positive-int? n) (<= n 100))))
      ) ;require!
      (limits obj '("maxWidth" "maxHeight" "maxBytes" "jpegQuality") #f #f)
    ) ;define
    (define (images obj)
      (limits obj '("maxPerMessage" "maxPerRequest") "resize" resize)
    ) ;define
    (define (project-model m)
      (define (v k)
        (field m k)
      ) ;define
      (require!
        (and (json-object? m)
          (equal? (v "object") "model")
          (every (lambda (k) (nonempty? (v k))) '("id" "name"))
          (member (v "api") '("openai-completions" "openai-responses"))
          (json-contains-key? m "reasoning")
          (boolean? (v "reasoning"))
          (level-map? (v "thinkingLevelMap") (v "reasoning"))
          (valid-input? (v "input"))
          (positive-int? (v "contextWindow"))
          (positive-int? (v "maxTokens"))
          (<= (v "maxTokens") (v "contextWindow"))
        ) ;and
      ) ;require!
      (let ((out (project m
                   '("id" "name" "api" "reasoning" "thinkingLevelMap" "input"
                     "contextWindow" "maxTokens")
                 ) ;project
            ) ;out
           ) ;
        ;; 写入器用 json-set 替换已有键；预留本地 schema，绝不复制服务端的值。
        (set! out (cons '("$schema" . null) out))
        (when (json-contains-key? m "cost")
          (set! out (cons (cons "cost" (cost (v "cost"))) out))
        ) ;when
        (if (json-contains-key? m "inputLimits")
          (cons (cons "inputLimits"
                  (limits (v "inputLimits") '("maxRequestBytes") "images" images)
                ) ;cons
            out
          ) ;cons
          out
        ) ;if
      ) ;let
    ) ;define
    (define (last-page? obj)
      (define (no-cursor? key)
        (let ((value (field obj key)))
          (or (not value) (json-null? value) (equal? value ""))
        ) ;let
      ) ;define
      (and (not (field obj "has_more"))
        (every no-cursor? '("next_cursor" "next" "next_page"))
      ) ;and
    ) ;define
    (define (decode body)
      (let* ((obj (string->json body)) (rows (field obj "data")))
        (require! (and (equal? (field obj "object") "list")
                    (last-page? obj)
                    (vector? rows)
                    (<= (vector-length rows) 4096)
                  ) ;and
        ) ;require!
        (list->vector (map project-model (vector->list rows)))
      ) ;let*
    ) ;define
    (define (stamp dir)
      (let ((cred (pi-find-oauth-credential provider (pi-load-auth dir))))
        (and cred
          (list (pi-credential-region cred)
            (pi-credential-access cred)
            (pi-credential-refresh cred)
          ) ;list
        ) ;and
      ) ;let
    ) ;define
    (define (%enabled-ids models)
      (unless (and (vector? models) (every string? (vector->list models)))
        (reject "expected model id array in provider config")
      ) ;unless
      (vector->list models)
    ) ;define
    ;; /model 先按供应商白名单装配；缺省的内置目录不含 gfcode-go-cn。
    (define (%enable-provider! dir base)
      (let* ((current (or (pi-auth-read-provider-whitelist dir) (pi-auth-builtin-provider-ids))
             ) ;current
             (merged (pi-auth-merge-provider-id current provider))
            ) ;
        (unless (equal? current merged)
          (%replace-text! base
            (string-append base "/providers.json")
            (json->string (list->vector merged) :indent 2)
            %rename!
          ) ;%replace-text!
        ) ;unless
      ) ;let*
    ) ;define

    (define (%sync-allowlists! dir ids)
      (let* ((base (string-append dir "/models"))
             (p (string-append base "/gfcode-go-cn.json"))
            ) ;
        (when (file-exists? p)
          (unless (path-stat-file? (path-stat p))
            (reject "unsafe provider config")
          ) ;unless
          (let ((obj (string->json (path-read-text p))))
            (when (json-contains-key? obj "models")
              (let* ((enabled (%enabled-ids (json-ref obj "models")))
                     (kept (filter (lambda (id) (member id ids)) enabled))
                     ;; 写入器按完成顺序逆序累积 ID；保留用户顺序，再按目录顺序补齐。
                     (active (delete-duplicates (append kept (reverse ids))))
                    ) ;
                (unless (equal? active enabled)
                  (%replace-text! base
                    p
                    (json->string (json-set obj "models" (list->vector active)) :indent 2)
                    %rename!
                  ) ;%replace-text!
                ) ;unless
              ) ;let*
            ) ;when
          ) ;let
        ) ;when
        (when (pair? ids)
          (%enable-provider! dir base)
        ) ;when
      ) ;let*
    ) ;define
    (define (go-name obj entries)
      ;; 不沿用旧路径：写入器按 ID 合并旧副本，目标替换成功后才清理。
      (let ((id (json-ref-string obj "id" "")))
        (if (string-contains? id "/")
          ;; 冒号不能用于 Windows 文件名；先转义 %，避免与字面量 %3A 冲突。
          (let ((stem (string-replace (string-replace id "%" "%25") ":" "%3A")))
            (require! (every (lambda (part) (%part? part #t)) (string-split stem "/")))
            (string-append stem ".json")
          ) ;let
          (let ((name (json-ref-string obj "name" "")))
            (require! (%part? name #t))
            (string-append name ".json")
          ) ;let
        ) ;if
      ) ;let
    ) ;define
    (define* (%go-write! config-dir
               models
               (replace! %rename!)
               (clean! delete-file)
               (complete? #f)
             ) ;%go-write!
      (%write-models! config-dir
        provider
        go-name
        %sync-allowlists!
        (lambda () #t)
        models
        replace!
        clean!
        complete?
      ) ;%write-models!
    ) ;define*
    (define (%sync-catalog! dir access refresh http write! session)
      (let ((site (pi-oauth-site dir))
            (snapshot (or session (lambda () (stamp dir))))
            (d (path->string (path dir)))
           ) ;
        (define (capture key)
          (let ((id (snapshot)))
            (lambda ()
              (and id
                (equal? site (pi-oauth-site dir))
                (equal? id (snapshot))
                (or (not (pair? id)) (and (equal? site (car id)) (equal? key (cadr id))))
              ) ;and
            ) ;lambda
          ) ;let
        ) ;define
        (%sync! dir
          (%context 'oauth access capture refresh)
          '(oauth)
          (string-append site "/api/v1/oauth2/gfcode_models")
          decode
          (lambda (rows current?)
            (if write!
              (write! d rows)
              (%write-models! d
                provider
                go-name
                %sync-allowlists!
                current?
                rows
                :complete? #t
              ) ;%write-models!
            ) ;if
          ) ;lambda
          http
        ) ;%sync!
      ) ;let
    ) ;define
  ) ;begin
) ;define-library
