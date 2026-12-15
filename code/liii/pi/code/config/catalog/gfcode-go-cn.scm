(define-library (liii pi code config catalog gfcode-go-cn)
  (export %go-write!)
  (import (scheme base)
    (scheme file)
    (only (srfi srfi-1) delete-duplicates)
    (liii path stat)
    (liii path)
    (liii list)
    (liii string)
    (liii json)
    (liii pi ai auth whitelist)
    (liii pi code config catalog writer)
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
      (let* ((id (json-ref-string obj "id" ""))
             ;; 冒号不能用于 Windows 文件名；先转义 %，避免与字面量 %3A 冲突。
             (stem (string-replace (string-replace id "%" "%25") ":" "%3A"))
            ) ;
        (require! (every (lambda (part) (%part? part #t)) (string-split stem "/")))
        (string-append stem ".json")
      ) ;let*
    ) ;define
    (define* (%go-write! config-dir
               models
               (replace! %rename!)
               (clean! delete-file)
               (complete? #f)
               (current? (lambda () #t))
             ) ;%go-write!
      (%write-models! config-dir provider go-name %sync-allowlists! current?
        models replace! clean! complete?
      ) ;%write-models!
    ) ;define*
  ) ;begin
) ;define-library
