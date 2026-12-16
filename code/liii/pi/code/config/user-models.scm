;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; 模型层合成：内置目录 < provider 文件（models/<p>.json）< 模型文件
;; （models/<p>/<m>.json）。字段级合并，模型文件未写的字段逐层回落。
(define-library (liii pi code config user-models)
  (import (scheme base)
    (scheme file)
    (scheme char)
    (liii base)
    (liii list)
    (liii string)
    (liii os)
    (liii pi ai models builtin)
    (only (liii pi ai providers minimax-cn) PI_MINIMAX_CN_BUILTIN_MODELS)
    (liii pi code all-in-one provider)
    (liii pi code config user-fs)
    (liii pi code config model-files)
    (liii pi code config catalog source)
    (liii pi code config user-providers)
    (liii pi ai auth oauth site)
    (liii pi code config types)
  ) ;import
  (export pi-user-provider-models
    pi-user-provider-model-list
    pi-user-model-exists?
  ) ;export
  (begin

    ;; ---------- 字段级合并 ----------

    (define (%field-key f)
      (if (symbol? (car f)) (symbol->string (car f)) (car f))
    ) ;define

    ;; override 写了的字段生效，其余从 base 取；结果键统一为字符串
    ;; headers 是对象级合并：上层提供默认值，下层覆盖同名 header，
    ;; 其他 header 保留；其余模型字段仍按整个字段覆盖。
    (define (%header-key? key)
      (equal? (%field-key key) "headers")
    ) ;define

    (define (%merge-header-objects base override)
      (let ((names (map car override)))
        (append override
          (filter
            (lambda (h) (not (find (lambda (name) (string-ci=? (car h) name)) names)))
            base
          ) ;filter
        ) ;append
      ) ;let
    ) ;define

    (define (%merge-fields base override)
      (let* ((base-headers (or (pi-user-dict-ref base "headers" #f) '()))
             (override-headers (pi-user-dict-ref override "headers" 'unset))
             (headers (cond ((eq? override-headers 'unset) base-headers)
                            ((pair? override-headers) (%merge-header-objects base-headers override-headers))
                            (else override-headers)
                      ) ;cond
             ) ;headers
             (base*
               (filter (lambda (f) (not (%header-key? f))) base)
             ) ;base*
             (override*
               (filter (lambda (f) (not (%header-key? f))) override)
             ) ;override*
             (keys (map %field-key override*))
            ) ;
        (append
          (map (lambda (f) (cons (%field-key f) (cdr f))) override*)
          (filter
            (lambda (f) (not (member (%field-key f) keys)))
            base*
          ) ;filter
          (if
            (or (pair? headers) (and headers (not (eq? headers 'unset))))
            (list (cons "headers" headers))
            '()
          ) ;if
        ) ;append
      ) ;let*
    ) ;define

    ;; 单模型合成：provider 层字段覆盖内置值，模型文件再覆盖其上
    (define (%compose-model p-fields base file-entry)
      (let* ((with-provider (if (pair? base) (%merge-fields base p-fields) p-fields))
             (merged (if file-entry (%merge-fields with-provider file-entry) with-provider))
            ) ;
        (if (pair? merged) merged #f)
      ) ;let*
    ) ;define

    ;; 合成结果补齐 id 并去掉重复 id 字段（优先保留数据中已声明的 id）
    (define (%with-id m-id merged)
      (let ((actual-id (or (pi-user-dict-ref merged "id" #f) m-id)))
        (cons (cons "id" actual-id)
          (filter
            (lambda (f) (not (equal? (%field-key f) "id")))
            merged
          ) ;filter
        ) ;cons
      ) ;let
    ) ;define

    ;; ---------- 内置目录 ----------

    (define (%builtin-table p-id)
      (let ((raw (pi-user-dict-ref PI_PROVIDER_BUILTIN_MODELS p-id '())))
        (cond ((vector? raw) (vector->list raw))
              ((list? raw) raw)
              (else '())
        ) ;cond
      ) ;let
    ) ;define

    (define (%find-builtin builtin m-id)
      (find (lambda (m) (string=? (pi-user-dict-ref m "id" "") m-id)) builtin)
    ) ;define

    (define (%builtin-ids builtin)
      (map (lambda (m) (pi-user-dict-ref m "id" "")) builtin)
    ) ;define

    ;; ---------- 模型文件 ----------

    ;; 判断模型是否存在于内置目录或模型文件中（ollama 允许本地任意模型）
    (define (pi-user-model-exists? config-dir p-id m-id)
      (and (string? p-id)
        (string? m-id)
        (cond
         ((%source-models config-dir p-id)
          =>
          (lambda (rows) (and (%find-builtin rows m-id) #t))
         ) ;
         (else
           (or (equal? p-id "ollama")
             (and (equal? p-id "all-in-one")
               (let ((models (all-in-one-models config-dir)))
                 (and
                   (find (lambda (m) (equal? (pi-user-dict-ref m "id" #f) m-id)) models)
                   #t
                 ) ;and
               ) ;let
             ) ;and
             (and (%find-builtin (%builtin-table p-id) m-id) #t)
             (let* ((path-str (pi-user-config-path config-dir "models" p-id (string-append m-id ".json"))
                    ) ;path-str
                   ) ;
               (or (and (file-exists? path-str) (pair? (pi-user-read-json path-str)))
                 (and (pair? (%find-model-file-by-id config-dir p-id m-id)) #t)
               ) ;or
             ) ;let*
           ) ;or
         ) ;else
        ) ;cond
      ) ;and
    ) ;define

    ;; ---------- provider 层字段 ----------

    ;; provider 文件的 baseUrl/api/headers（字段级覆盖内置值；支持 record 或 alist）
    (define (%runtime-fields config-dir p-entry p-id)
      (cond
       ((equal? p-id "gfcode-go-cn")
        (append
          (list (cons "baseUrl" (string-append (pi-oauth-site config-dir) "/gfcode")))
          (if p-entry
            (let ((headers (pi-provider-entry-headers p-entry)))
              (if headers (list (cons "headers" headers)) '())
            ) ;let
            '()
          ) ;if
        ) ;append
       ) ;
       ((not p-entry) '())
       (else (pi-user-provider-fields p-entry))
      ) ;cond
    ) ;define
    (define (pi-user-provider-fields p-entry)
      (let ((p-url (if (pi-provider-entry? p-entry)
                     (pi-provider-entry-base-url p-entry)
                     (pi-user-dict-ref p-entry "baseUrl" #f)
                   ) ;if
            ) ;p-url
            (p-api (if (pi-provider-entry? p-entry)
                     (pi-provider-entry-api p-entry)
                     (pi-user-dict-ref p-entry "api" #f)
                   ) ;if
            ) ;p-api
            (p-headers (pi-provider-entry-headers p-entry))
           ) ;
        (append (if p-url (list (cons "baseUrl" p-url)) '())
          (if p-api (list (cons "api" (pi-user-normalize-api p-api))) '())
          (if p-headers (list (cons "headers" p-headers)) '())
        ) ;append
      ) ;let
    ) ;define

    ;; ---------- 两种模式 ----------

    ;; 白名单模式：按白名单顺序逐个合成；查无此模型时告警忽略（支持字符串 id 或内联模型对象）
    (define (%whitelist-model config-dir p-id p-fields builtin m-spec)
      (cond
       ((pair? m-spec)
        (let* ((m-id (pi-user-dict-ref m-spec "id" ""))
               (base (or (%find-builtin builtin m-id) '()))
               (inline (%compose-model p-fields base m-spec))
               (file (%model-file config-dir p-id m-id))
               (merged (if (pair? file) (%merge-fields inline file) inline))
              ) ;
          (and merged (%with-id m-id merged))
        ) ;let*
       ) ;
       ((string? m-spec)
        (let* ((m-id m-spec)
               (file-entry (%model-file config-dir p-id m-id))
               (base
                 (or (%find-builtin builtin m-id)
                   (and file-entry '())
                   (if (or (equal? p-id "ollama") (null? builtin)) '() (%warn-missing p-id m-id))
                 ) ;or
               ) ;base
               (merged (and base (%compose-model p-fields base file-entry)))
              ) ;
          (and merged (%with-id m-id merged))
        ) ;let*
       ) ;
       (else #f)
      ) ;cond
    ) ;define

    (define (%warn-missing p-id m-id)
      (pi-user-warn (string-append "models/" p-id ".json: 模型 \"" m-id
                      "\" 在内置目录与模型文件中均不存在，已忽略"
                    ) ;string-append
      ) ;pi-user-warn
      #f
    ) ;define

    (define (%whitelist-models config-dir p-id p-fields builtin wl)
      (let ((valid (filter (lambda (x) (or (string? x) (pair? x))) wl)))
        (for-each
          (lambda (x)
            (unless (or (string? x) (pair? x))
              (pi-user-warn (string-append "models/" p-id ".json: models 元素必须是字符串或对象")
              ) ;pi-user-warn
            ) ;unless
          ) ;lambda
          wl
        ) ;for-each
        (filter (lambda (x) x)
          (map (lambda (m-id) (%whitelist-model config-dir p-id p-fields builtin m-id))
            valid
          ) ;map
        ) ;filter
      ) ;let
    ) ;define

    ;; 全量模式：内置目录逐个套 provider 字段（+ 同名模型文件），
    ;; 再追加目录中不在内置目录里的模型
    (define (%full-models config-dir p-id p-fields builtin)
      (let* ((extra
               (filter
                 (lambda (m) (not (member m (%builtin-ids builtin))))
                 (%directory-model-ids config-dir p-id)
               ) ;filter
             ) ;extra
             (from-builtin
               (map
                 (lambda (m)
                   (let* ((m-id (pi-user-dict-ref m "id" ""))
                          (merged (%compose-model p-fields m (%model-file config-dir p-id m-id)))
                         ) ;
                     (%with-id m-id merged)
                   ) ;let*
                 ) ;lambda
                 builtin
               ) ;map
             ) ;from-builtin
             (from-dir
               (filter (lambda (x) x)
                 (map
                   (lambda (m-id)
                     (let ((merged (%compose-model p-fields '() (%model-file config-dir p-id m-id))))
                       (and merged (%with-id m-id merged))
                     ) ;let
                   ) ;lambda
                   extra
                 ) ;map
               ) ;filter
             ) ;from-dir
            ) ;
        (append from-builtin from-dir)
      ) ;let*
    ) ;define

    ;; 白名单之外但仍存在于内置目录/模型文件中的模型（配置视图里灰显为不可用）
    (define (%non-whitelist-models config-dir p-id p-fields builtin wl)
      (let* ((known (append (%builtin-ids builtin) (%directory-model-ids config-dir p-id)))
             (rest
               (filter (lambda (m-id) (not (member m-id wl))) known)
             ) ;rest
            ) ;
        (filter (lambda (x) x)
          (map
            (lambda (m-id)
              (let* ((base (or (%find-builtin builtin m-id) '()))
                     (merged (%compose-model p-fields base (%model-file config-dir p-id m-id)))
                    ) ;
                (and merged (%with-id m-id merged))
              ) ;let*
            ) ;lambda
            rest
          ) ;map
        ) ;filter
      ) ;let*
    ) ;define

    ;; 同步目录只含身份信息。按模型实际协议补齐缺失能力，已有本地配置优先。
    (define (%synced-thinking-defaults p-id id)
      (cond
       ((and (equal? p-id "minimax-cn") (equal? id "MiniMax-M4"))
        (filter (lambda (field) (member (car field) '("reasoning"
                                                      "thinkingLevelMap")))
          (or (%find-builtin PI_MINIMAX_CN_BUILTIN_MODELS id) '())
        ) ;filter
       ) ;
       ((equal? p-id "qwen-token-plan-cn")
        (let ((middle
                (cond ((member id '("qwen3.8-max" "qwen3.8-flash")) "medium")
                      ((equal? id "qwen4-max") "high")
                      (else #f)
                ) ;cond
              ) ;middle
             ) ;
          (and middle
            `(("reasoning" . #t)
              ("compat"
               ("thinkingFormat" . "qwen")
               ("supportsReasoningEffort" . #t))
              ("thinkingLevelMap"
               ("off" . "off")
               ("low" . "low")
               (,middle . ,middle)
               ("xhigh" . "xhigh")))
          ) ;and
        ) ;let
       ) ;
       (else #f)
      ) ;cond
    ) ;define

    ;; 给模型条目追加可用标记
    (define (%mark n m)
      (append m (list (cons "enabled" (and n #t))))
    ) ;define

    (define (%resolve-entry config-dir p-id entry)
      (if (eq? entry 'not-supplied) (pi-load-provider-entry config-dir p-id) entry)
    ) ;define

    (define (source-view p-id rows wl fields marked?)
      (define (compose m enabled?)
        (let* ((id (pi-user-dict-ref m "id" ""))
               (fallback (%synced-thinking-defaults p-id id))
               (inline (and wl (%find-builtin (filter pair? wl) id)))
               (defaults (if inline (%merge-fields fields inline) fields))
               (merged (%merge-fields defaults m))
               (entry (if (pair? fallback) (%merge-fields fallback merged) merged))
              ) ;
          (if marked? (%mark enabled? entry) entry)
        ) ;let*
      ) ;define
      (let* ((ids
               (and wl (map (lambda (s) (if (pair? s) (pi-user-dict-ref s "id" #f) s)) wl))
             ) ;ids
             (enabled
               (if ids
                 (filter pair?
                   (map (lambda (id) (and (string? id) (%find-builtin rows id))) ids)
                 ) ;filter
                 rows
               ) ;if
             ) ;enabled
            ) ;
        (append (map (lambda (m) (compose m #t)) enabled)
          (if (and marked? ids)
            (map (lambda (m) (compose m #f))
              (filter (lambda (m) (not (member m enabled))) rows)
            ) ;map
            '()
          ) ;if
        ) ;append
      ) ;let*
    ) ;define

    ;; 配置视图用的完整模型列表：
    ;;   可用（白名单内）在前，不可用（被白名单过滤）在后，各带 "enabled" 标记
    (define* (pi-user-provider-model-list config-dir p-id (entry 'not-supplied))
      (if (equal? p-id "all-in-one")
        (map (lambda (m) (%mark #t m)) (all-in-one-models config-dir))
        (let* ((p-entry (%resolve-entry config-dir p-id entry))
               (p-fields (%runtime-fields config-dir p-entry p-id))
               (wl (and p-entry (pi-provider-entry-models p-entry)))
               (rows (%source-models config-dir p-id))
               (builtin (and (not rows) (%builtin-table p-id)))
              ) ;
          (cond (rows (source-view p-id rows wl p-fields #t))
                (wl
                  (append (map (lambda (m) (%mark #t m))
                            (%whitelist-models config-dir p-id p-fields builtin wl)
                          ) ;map
                    (map (lambda (m) (%mark #f m))
                      (%non-whitelist-models config-dir p-id p-fields builtin wl)
                    ) ;map
                  ) ;append
                ) ;wl
                (else (map (lambda (m) (%mark #t m)) (%full-models config-dir p-id p-fields builtin))
                ) ;else
          ) ;cond
        ) ;let*
      ) ;if
    ) ;define*

    ;; provider 的模型列表（对外入口）
    (define* (pi-user-provider-models config-dir p-id (entry 'not-supplied))
      (if (equal? p-id "all-in-one")
        (all-in-one-models config-dir)
        (let* ((p-entry (%resolve-entry config-dir p-id entry))
               (p-fields (%runtime-fields config-dir p-entry p-id))
               (wl (and p-entry (pi-provider-entry-models p-entry)))
               (rows (%source-models config-dir p-id))
               (builtin (and (not rows) (%builtin-table p-id)))
              ) ;
          (cond (rows (source-view p-id rows wl p-fields #f))
                (wl (%whitelist-models config-dir p-id p-fields builtin wl))
                (else (%full-models config-dir p-id p-fields builtin))
          ) ;cond
        ) ;let*
      ) ;if
    ) ;define*

  ) ;begin
) ;define-library
