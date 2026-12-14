;; pi-write-model-files!
;; 将投影后的模型对象写入供应商目录。
;;
;; 语法
;; ----
;; (pi-write-model-files! config-dir models [replace! clean! complete?])
;;
;; 参数
;; ----
;; config-dir 为配置目录；models 为模型对象向量。按 id 命名，/ 分隔子目录，name 仅用于展示。
;;
;; 返回值
;; ----
;; complete? 为真时，全部写入完成后清理完整列表之外的模型及空目录，并启用本次返回的全部模型。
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
      (lambda (id) (list (cons "id" id) (cons "name" (substring id 3))))
      ids
    ) ;map
  ) ;list->vector
) ;define
(with-temp-dir
  (lambda (dir)
    (define root (path-join dir "models/gfcode-go-cn"))
    (define a (path-join root "ns/a.json"))
    (define b (path-join root "ns/b.json"))
    (define old (path-join root "ns/legacy.json"))
    (define original "{\"id\":\"ns/a\",\"optional\":true}")
    (define (run . ids)
      (pi-write-model-files! dir (apply batch ids))
    ) ;define
    (run)
    (check-false (path-exists? root))
    (path-mkdir (path-join root "ns") :parents #t)
    (path-write-text a original)
    (path-write-text old "{\"id\":\"ns/a\"}")
    (for-each (lambda (id) (check-catch 'model-write-error (run "ns/a" id)))
      '("ns/.." "ns/" "/ns" "ns/A" "ns/a//b" "ns/a\\b" "ns/CON")
    ) ;for-each
    (for-each (lambda (text)
                (path-write-text b text)
                (check-catch 'model-write-error (run "ns/a" "ns/b"))
                (check (path-read-text a) => original)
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
    (check (path-read-text a) => original)
    (check-true (path-exists? old))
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
        (check-catch 'model-write-error (run "ns/new"))
      ) ;let*
    ) ;unless
  ) ;lambda
) ;with-temp-dir

(with-temp-dir
  (lambda (dir)
    (define (model id name)
      `(("id" . ,id) ("name" . ,name))
    ) ;define
    (define (run . models)
      (pi-write-model-files! dir (list->vector models) :complete? #t)
    ) ;define
    (define id "plain-id")
    (define m (model id "模型 V2"))
    (define root (path-join dir "models/gfcode-go-cn"))
    (define file (path-join root "plain-id.json"))
    (define old (path-join root "模型 V2.json"))
    (define local (json->string (cons '("maxTokens" . 512) m)))
    (for-each (lambda (bad)
                (check-catch 'model-write-error (run m bad))
                (check-false (path-exists? file))
              ) ;lambda
      (list (model id "Other")
        (model "PLAIN-ID" "Other")
        (model "CON" "Other")
        (model "bad." "Other")
        (model "bad " "Other")
        '(("name" . "Missing ID"))
      ) ;list
    ) ;for-each
    (path-mkdir (path-parent old) :parents #t)
    (path-write-text old local)
    (check (json-ref (%model-file dir "gfcode-go-cn" id) "name") => "模型 V2")
    (check (pi-write-model-files! dir (vector m) :replace! (lambda args #f) :complete? #t)
      =>
      `((completed) (failed . ,id))
    ) ;check
    (check (path-read-text old) => local)
    (check-false (path-exists? file))
    (run m)
    (check-false (path-exists? old))
    (check (json-ref (string->json (path-read-text file)) "maxTokens") => 512)
    (run m)
    (check (%directory-model-ids dir "gfcode-go-cn") => (list id))
    (check (json-ref (string->json (path-read-text file)) "id") => id)
    (run m (model "other" "模型 V2"))
    (check-true (path-exists? (path-join root "other.json")))
    (check-true (path-exists? file))
    (run (model id "Renamed/Display"))
    (check (json-ref (string->json (path-read-text file)) "name")
      =>
      "Renamed/Display"
    ) ;check
    (check (json-ref (%model-file dir "gfcode-go-cn" id) "maxTokens") => 512)
    (check (%directory-model-ids dir "gfcode-go-cn") => (list id))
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
    (check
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
      =>
      '((completed "ns/a") (failed . "ns/b"))
    ) ;check
    (check-true (exists? stale))
    (check-true (exists? shared))
    (pi-write-model-files! dir (batch "ns/a") :complete? #t :replace! replace)
    (check-false (exists? stale))
    (check-false (exists? shared))
    (check-true (exists? (path-join root "ns/a.json")))
    (check-false (exists? (path-join root "a.json")))
    (check-true (exists? keep))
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
    (define models (batch "ns/a" "ns/new" "ns/b" "ns/last"))
    (define providers (path-join dir "models/providers.json"))
    (path-mkdir (path-parent config))
    (path-write-text config (json->string original))
    (pi-write-model-files! dir models)
    (pi-write-model-files! dir models :complete? #t :replace! (lambda args #f))
    (check (settings) => original)
    (check-false (path-exists? providers))
    (pi-write-model-files! dir models :complete? #t)
    (check (settings)
      =>
      (json-set original "models" #("ns/b" "ns/a" "ns/new" "ns/last"))
    ) ;check
    (pi-write-model-files! dir #() :complete? #t)
    (check (settings) => (json-set original "models" #()))
  ) ;lambda
) ;with-temp-dir

(with-temp-dir
  (lambda (dir)
    (define root (path-join dir "models/gfcode-go-cn"))
    (define a (path-join root "old/a.json"))
    (define b (path-join root "b.json"))
    (define target (path-join root "org/a.json"))
    (define local
      "{\"id\":\"org/a\",\"contextWindow\":32768,\"maxTokens\":4096,\"thinkingLevelMap\":{\"medium\":\"medium\",\"max\":null}}"
    ) ;define
    (define rows
      #((("id" . "org/a")
         ("name" . "模型 V2")
         ("contextWindow" . 65536)
         ("maxTokens" . 8192)
         ("thinkingLevelMap" ("medium" . "low") ("high" . "high")))
      ) ;#
    ) ;define
    (define (run)
      (pi-write-model-files! dir rows :complete? #t)
    ) ;define
    (path-mkdir (path-parent a) :parents #t)
    (path-write-text a local)
    (path-write-text b "{\"id\":\"org/a\"}")
    (check-catch 'model-write-error (run))
    (check-false (path-exists? target))
    (check (path-read-text a) => local)
    (path-write-text b
      "{\"id\":\"org/a\",\"name\":\"V1\",\"contextWindow\":32768,\"maxTokens\":4096,\"thinkingLevelMap\":{\"max\":null,\"medium\":\"medium\"}}"
    ) ;path-write-text
    (check
      (cdr (assoc 'failed
             (pi-write-model-files! dir rows :complete? #t :clean! (lambda args #f))
           ) ;assoc
      ) ;cdr
      =>
      "org/a"
    ) ;check
    (check (path-read-text a) => local)
    (let ((m (string->json (path-read-text target))))
      (check (json-ref m "contextWindow") => 32768)
      (check (json-ref m "maxTokens") => 4096)
      (check-false (json-contains-key? (json-ref m "thinkingLevelMap") "high"))
      (path-write-text target (json->string (json-set m "maxTokens" 1024)))
    ) ;let
    (run)
    (check-false (path-exists? a))
    (check-false (path-exists? b))
    (check (json-ref (string->json (path-read-text target)) "maxTokens") => 1024)
  ) ;lambda
) ;with-temp-dir

(with-temp-dir
  (lambda (dir)
    (define root (path-join dir "models/gfcode-go-cn"))
    (define id "deepseek-ai/deepseek1017")
    (define target (path-join root "deepseek-ai/deepseek1017.json"))
    (define other (path-join root "other/v2/deepseek1017.json"))
    (define flat (path-join root "Display.json"))
    (define (model key)
      `(("id" . ,key) ("name" . "Display"))
    ) ;define
    (define (run . ids)
      (pi-write-model-files! dir (list->vector (map model ids)) :complete? #t)
    ) ;define
    (for-each (lambda (bad) (check-catch 'model-write-error (run bad)))
      '("/abs" "org/" "a//b" "a/../b" "./b" "org/CON" "org/a\\b")
    ) ;for-each
    (check-false (path-exists? root))
    (run id "other/v2/deepseek1017" "plain" "org/a:fast" "org/a%3Afast")
    (check-true (path-exists? (path-join root "org/a%3Afast.json")))
    (check-true (path-exists? (path-join root "org/a%253Afast.json")))
    (check (json-ref (string->json (path-read-text target)) "id") => id)
    (check (json-ref (string->json (path-read-text other)) "id")
      =>
      "other/v2/deepseek1017"
    ) ;check
    (check-false (path-exists? flat))
    (check
      (json-ref (string->json (path-read-text (path-join root "plain.json"))) "id")
      =>
      "plain"
    ) ;check
    ;; Both the unrelated destination and the original flat copy must survive preflight failure.
    (path-write-text target "{\"id\":\"unrelated\"}")
    (path-write-text flat (json->string (model id)))
    (check-catch 'model-write-error (run id))
    (check (path-read-text target) => "{\"id\":\"unrelated\"}")
    (check (path-read-text flat) => (json->string (model id)))
    (delete-file (path->string target))
    (check (pi-write-model-files! dir
             (vector (model id))
             :replace!  (lambda args #f)
             :complete? #t
           ) ;pi-write-model-files!
      =>
      `((completed) (failed . ,id))
    ) ;check
    (check (path-read-text flat) => (json->string (model id)))
    (check-true (path-exists? other))
    (run id)
    (check-false (path-exists? flat))
    (let ((text (path-read-text target)))
      (run id)
      (check (path-read-text target) => text)
      (check (%directory-model-ids dir "gfcode-go-cn") => (list id))
      (check (json-ref (%model-file dir "gfcode-go-cn" id) "name") => "Display")
    ) ;let
  ) ;lambda
) ;with-temp-dir

(check-report)
