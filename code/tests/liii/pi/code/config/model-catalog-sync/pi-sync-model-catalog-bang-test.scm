;; pi-sync-model-catalog!
;; 按本站授权目录更新本地模型，测试不连接外网。
;;
;; 语法
;; ----
;; (pi-sync-model-catalog! dir cfg [get access refresh write! session])
;; 参数
;; ----
;; dir 为配置目录；可注入传输、凭据解析、写入及会话快照。
;; 返回值
;; ----
;; 成功或部分成功返回写入器报告；提交前失败抛 catalog-error。
(import (liii check)
  (liii list)
  (liii os)
  (liii json)
  (liii tempfile)
  (liii path)
  (liii pi code config model-catalog-sync)
  (liii pi code config model-files)
  (liii pi code config model-writer)
  (liii pi code config user-models)
) ;import
(check-set-mode! 'report-failed)

(define model
  "{\"object\":\"model\",\"id\":\"gateway/v2/model:fast\",\"name\":\"模型 V2\",\"api\":\"openai-responses\",\"reasoning\":true,\"thinkingLevelMap\":{\"medium\":\"low\"},\"input\":[\"text\"],\"contextWindow\":99,\"maxTokens\":9,\"baseUrl\":\"ignored\",\"$schema\":\"ignored\",\"cost\":{\"input\":0,\"output\":2,\"cacheRead\":0,\"cacheWrite\":1},\"inputLimits\":{\"images\":{\"resize\":{\"jpegQuality\":80,\"extra\":9}}}}"
) ;define

(define (batch rows)
  (string-append "{\"object\":\"list\",\"data\":[" rows "]}")
) ;define

(define (changed-model entry)
  (json->string
    (cons entry
      (filter
        (lambda (kv) (not (equal? (car kv) (car entry))))
        (string->json model)
      ) ;filter
    ) ;cons
  ) ;json->string
) ;define
(with-temp-dir
  (lambda (dir)
    (define root (path-join dir "models/gfcode-go-cn"))
    (define file (path-join root "gateway/v2/model%3Afast.json"))
    (define gets 0)
    (define refreshes 0)
    (define writes 0)
    (define identity 'first)
    (define (sync codes body refreshed switch?)
      (pi-sync-model-catalog! dir
        '()
        (lambda (url access)
          (check-false (path-exists? (path-join dir ".model-catalog-commit")))
          (check url => "http://127.0.0.1:1/site/api/v1/oauth2/gfcode_models")
          (check access => (if (= gets 0) "first" "second"))
          (set! gets (+ gets 1))
          (when switch?
            (set! identity 'other)
          ) ;when
          (let ((status (car codes)))
            (set! codes (cdr codes))
            (cons status body)
          ) ;let
        ) ;lambda
        (lambda () "first")
        (lambda (key) (set! refreshes (+ refreshes 1)) refreshed)
        (lambda (d models)
          (check-true (path-exists? (path-join dir ".model-catalog-commit")))
          (set! writes (+ writes 1))
          (pi-write-model-files! d models :complete? #t)
        ) ;lambda
        (lambda () identity)
      ) ;pi-sync-model-catalog!
    ) ;define
    (path-mkdir (path-join dir "models"))
    (path-write-text (path-join dir "models/gfcode-go-cn.json")
      "{\"baseUrl\":\"http://127.0.0.1:1/site\"}"
    ) ;path-write-text
    (path-mkdir (path-join dir "models/gfcode-go-cn"))
    (path-write-text (path-join dir "models/gfcode-go-cn/old.json")
      "{\"id\":\"gateway/v2/model:fast\",\"name\":\"模型 V1\",\"api\":\"obsolete\",\"baseUrl\":\"obsolete\",\"contextWindow\":32768,\"maxTokens\":4096,\"thinkingLevelMap\":{\"medium\":\"medium\",\"max\":null}}"
    ) ;path-write-text
    (sync '(401 200) (batch model) "second" #f)
    (check (list gets refreshes writes) => '(2 1 1))
    (check-false (path-exists? (path-join dir "models/gfcode-go-cn/old.json")))
    (check-true (path-exists? file))
    (check (%directory-model-ids dir "gfcode-go-cn") => '("gateway/v2/model:fast"))
    (set! gets 0)
    (sync '(200) (batch (changed-model '("owned_by" . "../ignored"))) #f #f)
    (check
      (filter
        (lambda (s) (not (member s '("." ".."))))
        (vector->list (listdir (path->string root)))
      ) ;filter
      =>
      '("gateway")
    ) ;check
    (let ((m (%model-file dir "gfcode-go-cn" "gateway/v2/model:fast")))
      (define keys
        '("$schema" "id" "name" "api" "reasoning" "thinkingLevelMap" "input"
          "contextWindow" "maxTokens" "cost" "inputLimits")
      ) ;define
      (check (length (json-keys m)) => (length keys))
      (for-each (lambda (key) (check-true (json-contains-key? m key))) keys)
      (check (json-ref m "$schema")
        =>
        "https://case-lambda.org/agent/model.schema.json"
      ) ;check
      (check (json-ref m "name") => "模型 V2")
      (check (json-ref m "api") => "openai-responses")
      (check (json-ref m "contextWindow") => 32768)
      (check (json-ref m "maxTokens") => 4096)
      (check (json-ref m "thinkingLevelMap")
        =>
        '(("medium" . "medium") ("max" . null))
      ) ;check
      (check (json-ref (json-ref m "cost") "output") => 2)
      (let ((r (json-ref (json-ref (json-ref m "inputLimits") "images") "resize")))
        (check (json-ref r "jpegQuality") => 80)
        (check-false (json-contains-key? r "extra"))
      ) ;let
      (check-false (json-contains-key? m "baseUrl"))
    ) ;let
    (path-write-text file
      (json->string (json-drop (string->json (path-read-text file)) "maxTokens"))
    ) ;path-write-text
    (set! gets 0)
    (sync '(200) (batch (changed-model '("name" . "New name"))) #f #f)
    (let ((loaded (pi-user-provider-models dir "gfcode-go-cn")))
      (check (map (lambda (row) (json-ref row "id")) loaded)
        =>
        '("gateway/v2/model:fast")
      ) ;check
      (check (json-ref (car loaded) "name") => "New name")
    ) ;let
    (let ((m (string->json (path-read-text file))))
      (check (json-ref m "maxTokens") => 9)
      (check (json-ref m "contextWindow") => 32768)
      (check (json-ref m "thinkingLevelMap" "max") => 'null)
    ) ;let
    (for-each
      (lambda (args)
        (set! gets 0)
        (set! identity 'first)
        (set! writes 0)
        (set! refreshes 0)
        (check-catch 'catalog-error (apply sync (car args)))
        (check (list gets refreshes writes) => (cadr args))
      ) ;lambda
      (append
        (map
          (lambda (status) (list (list (list status) "" #f #f) '(1 0 0)))
          '(301 403 404 429 500)
        ) ;map
        (map
          (lambda (entry)
            (list (list '(200) (batch (changed-model entry)) #f #f) '(1 0 0))
          ) ;lambda
          '(("id" . "")
            ("name" . "")
            ("reasoning" . "true")
            ("input" . #("text" "text"))
            ("maxTokens" . 100)
            ("api" . "unknown")
            ("thinkingLevelMap" ("other" . "low"))
            ("cost" . -1)
            ("inputLimits" ("maxRequestBytes" . 0)))
        ) ;map
        (list
          (list
            (list '(200)
              (json->string `(("object" . "list")
                              ("data" . ,(make-vector 4097 'null))))
              #f
              #f
            ) ;list
            '(1 0 0)
          ) ;list
          (list (list '(200) "{\"object\":\"list\",\"data\":[],\"has_more\":true}" #f #f)
            '(1 0 0)
          ) ;list
          (list (list '(200) "{\"object\":\"list\",\"data\":[],\"next_page\":2}" #f #f)
            '(1 0 0)
          ) ;list
          (list (list '(200) (batch (string-append model "," model)) #f #f) '(1
                                                                              0
                                                                              0))
          ;; A 401 for a replaced session cannot consume the new refresh token.
          (list (list '(401) "" "second" #t) '(1 0 0))
          (list (list '(401 401) "" "second" #f) '(2 1 0))
          (list (list '(401) "" #f #f) '(1 1 0))
          (list (list '(200) (batch (string-append model ",{}")) #f #f) '(1 0 0))
          (list (list '(200) (batch model) #f #t) '(1 0 0))
        ) ;list
      ) ;append
    ) ;for-each
    (check-true (path-exists? file))
    (set! gets 0)
    (set! gets 0)
    (set! writes 0)
    (check-catch 'catalog-error
      (pi-sync-model-catalog! dir
        '()
        (lambda args
          (path-write-text (path-join dir "models/gfcode-go-cn.json")
            "{\"baseUrl\":\"http://127.0.0.1:1/other\"}"
          ) ;path-write-text
          (cons 200 (batch ""))
        ) ;lambda
        (lambda () "first")
        #f
        (lambda args (set! writes (+ 1 writes)))
        (lambda () 'same)
      ) ;pi-sync-model-catalog!
    ) ;check-catch
    (check writes => 0)
    (check-true (path-exists? file))
    (path-write-text (path-join dir "models/gfcode-go-cn.json")
      "{\"baseUrl\":\"http://127.0.0.1:1/site\"}"
    ) ;path-write-text
    (set! identity 'first)
    (set! writes 0)
    (sync '(200) (batch "") #f #f)
    (check (list gets writes) => '(1 1))
    (check (pi-user-provider-models dir "gfcode-go-cn") => '())
    (check-false (path-exists? file))
    (check-true (path-exists? (path-join dir "models/gfcode-go-cn")))
  ) ;lambda
) ;with-temp-dir

(check-report)
