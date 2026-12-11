;; pi-write-model-files!
;; 将投影后的模型对象写入供应商目录。
;;
;; 语法
;; ----
;; (pi-write-model-files! config-dir models [replace! clean! complete?])
;;
;; 参数
;; ----
;; config-dir 为配置目录；models 为模型对象向量。owned_by/name 决定文件路径，id 保持为请求标识。
;;
;; 返回值
;; ----
;; complete? 为真时，全部写入完成后清理完整列表之外的模型及空目录，并从已有启用白名单中移除下架 ID。
;; 返回 completed、failed；预检失败抛 model-write-error，不修改任何文件。
(import (scheme base)
  (scheme file)
  (liii path)
  (liii json)
  (liii check)
  (liii tempfile)
  (liii os)
  (liii subprocess)
  (liii pi code config model-files)
  (liii pi code config model-writer)
) ;import
(check-set-mode! 'report-failed)

(define (batch . ids)
  (list->vector
    (map
      (lambda (id)
        (list (cons "id" id) (cons "owned_by" "ns") (cons "name" (substring id 3)))
      ) ;lambda
      ids
    ) ;map
  ) ;list->vector
) ;define
(with-temp-dir
  (lambda (dir)
    (define root (path-join dir "models/gfcode-go-cn"))
    (define a (path-join root "ns/a.json"))
    (define b (path-join root "ns/b.json"))
    (define old (path-join root "legacy.json"))
    (define (run . ids)
      (pi-write-model-files! dir (apply batch ids))
    ) ;define
    (run)
    (check-false (path-exists? root))
    (path-mkdir (path-join root "ns") :parents #t)
    (path-write-text a "{\"optional\":true}")
    (path-write-text old "{\"id\":\"ns/a\"}")
    (for-each (lambda (id) (check-catch 'model-write-error (run "ns/a" id)))
      '("ns/.." "ns/" "/ns" "ns/A" "ns/a/b" "ns/a\\b" "ns/CON")
    ) ;for-each
    (for-each (lambda (text)
                (path-write-text b text)
                (check-catch 'model-write-error (run "ns/a" "ns/b"))
                (check (path-read-text a) => "{\"optional\":true}")
              ) ;lambda
      '("bad" "{\"id\":\"ns/c\"}")
    ) ;for-each
    (delete-file (path->string b))
    (check
      (cdr (assoc 'failed (pi-write-model-files! dir (batch "ns/a") (lambda args #f)))
      ) ;cdr
      =>
      "ns/a"
    ) ;check
    (check (path-read-text a) => "{\"optional\":true}")
    (check
      (cdr (assoc 'failed
             (pi-write-model-files! dir (batch "ns/a") :clean! (lambda args #f))
           ) ;assoc
      ) ;cdr
      =>
      "ns/a"
    ) ;check
    (check-true (path-exists? old))
    (run "ns/a" "ns/b")
    (check-false (path-exists? old))
    (let ((text (path-read-text a)))
      (run "ns/a")
      (check (path-read-text a) => text)
      (check-false (json-contains-key? (string->json text) "optional"))
    ) ;let
    (check-true (path-exists? b))
    (check (json-ref (%model-file dir "gfcode-go-cn" "ns/a") "id") => "ns/a")
    (unless (os-windows?)
      (let* ((link (path->string (path-join root "alias")))
             (proc
               (process-spawn (list "ln" "-s" (path->string (path-parent a)) link))
             ) ;proc
            ) ;
        (check (process-wait proc 5000) => 0)
        (process-close proc)
        (check-catch 'model-write-error (run "alias/a"))
      ) ;let*
    ) ;unless
  ) ;lambda
) ;with-temp-dir

(with-temp-dir
  (lambda (dir)
    (define (model id owner name)
      `(("id" . ,id) ("owned_by" . ,owner) ("name" . ,name))
    ) ;define
    (define (run . models)
      (pi-write-model-files! dir (list->vector models))
    ) ;define
    (define m (model "gateway/model" "team" "模型 V2"))
    (define file (path-join dir "models/gfcode-go-cn/team/模型 V2.json"))
    (for-each (lambda (bad)
                (check-catch 'model-write-error (run m bad))
                (check-false (path-exists? file))
              ) ;lambda
      (list (model "other" "team" "模型 V2")
        (model "other" "TEAM" "safe")
        (model "other" "../owner" "safe")
        (model "other" "team" "bad/name")
        '(("id" . "only"))
      ) ;list
    ) ;for-each
    (run m)
    (check (json-ref (string->json (path-read-text file)) "id") => "gateway/model")
    (check (json-ref (%model-file dir "gfcode-go-cn" "gateway/model") "name")
      =>
      "模型 V2"
    ) ;check
    (run (model "gateway/model" "another" "Renamed"))
    (check-false (path-exists? file))
    (check (json-ref (%model-file dir "gfcode-go-cn" "gateway/model") "name")
      =>
      "Renamed"
    ) ;check
  ) ;lambda
) ;with-temp-dir

(with-temp-dir
  (lambda (dir)
    (define root (path-join dir "models/gfcode-go-cn"))
    (define stale (path-join root "retired/old-name.json"))
    (define shared (path-join root "ns/wrong-name.json"))
    (define keep (path-join root "retired/.keep"))
    (define foreign (path-join dir "models/other/model.json"))
    (define config (path-join dir "models/gfcode-go-cn.json"))
    (define unknown (path-join root "notes.json"))
    (define (exists? p)
      (path-exists? p)
    ) ;define
    (define (replace tmp target)
      (check-true (exists? stale))
      (path-write-text target (path-read-text tmp))
      #t
    ) ;define
    (path-mkdir (path-parent stale) :parents #t)
    (path-mkdir (path-parent foreign) :parents #t)
    (path-mkdir (path-parent shared))
    (for-each (lambda (p) (path-write-text p "{\"id\":\"NS/A\"}"))
      (list shared stale foreign)
    ) ;for-each
    (path-write-text config "{}")
    (path-write-text keep "")
    (path-write-text unknown "not JSON")
    (unless (os-windows?)
      (let ((p
              (process-spawn (list "ln"
                               "-s"
                               (path->string (path-parent foreign))
                               (path->string (path-join root "outside"))
                             ) ;list
              ) ;process-spawn
            ) ;p
           ) ;
        (check (process-wait p 5000) => 0)
        (process-close p)
      ) ;let
    ) ;unless
    (pi-write-model-files! dir
      (batch "ns/a" "ns/b")
      :complete? #t
      :replace!
      (lambda (tmp target)
        (and
          (not (equal? target (path->string (path-join root "ns/b.json"))))
          (replace tmp target)
        ) ;and
      ) ;lambda
    ) ;pi-write-model-files!
    (check-true (exists? stale))
    (check-true (exists? shared))
    (pi-write-model-files! dir (batch "ns/a") :complete? #t :replace! replace)
    (check-false (exists? stale))
    (check-false (exists? shared))
    (check-true (exists? (path-join root "ns/a.json")))
    (let ((r (pi-write-model-files! dir #() :complete? #t :clean! (lambda args #f))))
      (check (cdr (assoc 'failed r)) => 'cleanup)
    ) ;let
    (pi-write-model-files! dir #() :complete? #t)
    (check-false (exists? (path-join root "ns")))
    (for-each (lambda (p) (check-true (exists? p)))
      (list keep unknown foreign config root)
    ) ;for-each
    (check-false
      (cdr
        (assoc 'failed
          (pi-write-model-files! dir
            #()
            :complete? #t
            :clean!    (lambda args (error "unexpected deletion"))
          ) ;pi-write-model-files!
        ) ;assoc
      ) ;cdr
    ) ;check-false
    (check-true (exists? keep))
  ) ;lambda
) ;with-temp-dir

(with-temp-dir
  (lambda (dir)
    (define config (path-join dir "models/gfcode-go-cn.json"))
    (define original
      '(("baseUrl" . "https://example.invalid")
        ("models" . #("ns/b" "ns/gone" "ns/a")))
    ) ;define
    (define (settings)
      (string->json (path-read-text config))
    ) ;define
    (define models (batch "ns/a" "ns/new" "ns/b"))
    (path-mkdir (path-parent config))
    (path-write-text config (json->string original))
    (pi-write-model-files! dir models)
    (pi-write-model-files! dir models :complete? #t :replace! (lambda args #f))
    (check (settings) => original)
    (pi-write-model-files! dir models :complete? #t)
    (check (settings) => (json-set original "models" #("ns/b" "ns/a")))
    (pi-write-model-files! dir #() :complete? #t)
    (check (settings) => (json-set original "models" #()))
  ) ;lambda
) ;with-temp-dir

(check-report)
