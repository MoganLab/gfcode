;; deepseek-catalog
;; 验证已存 Key、完整列表、文件优先与各供应商的同步边界。
;; 语法
;; ----
;; gf test code/tests/e2e/deepseek-catalog-test.scm
;; 参数
;; ----
;; 无；临时配置、注入 GET 和回环 token 计数器。
;; 返回值
;; ----
;; 无；错误响应、无凭据和旧任务不得清理现有目录。
(import (scheme base)
  (liii check)
  (liii json)
  (liii list)
  (liii os)
  (liii path)
  (liii string)
  (liii subprocess)
  (liii tempfile)
  (liii pi ai thinking)
  (liii pi code config user-models)
  (liii pi code config model-catalog-sync)
  (liii pi code config models-http-list deepseek)
  (liii pi code config models-http-list kimi-coding)
  (liii pi code config models-http-list models-public writer)
) ;import
(load (if (file-exists? "tests/e2e/oauth-site-support.scm")
        "tests/e2e/oauth-site-support.scm"
        "code/tests/e2e/oauth-site-support.scm"
      ) ;if
) ;load
(load (fixture "catalog-format-support.scm"))
(check-set-mode! 'report-failed)

(define ds "deepseek")

(define (row id)
  `(("id" . ,id) ("object" . "model") ("owned_by" . "deepseek"))
) ;define

(define (body . rows)
  (json->string `(("object" . "list") ("data" . ,(list->vector rows))))
) ;define

(define flash
  (append (row "deepseek-flash")
    '(("name" . "Flash")
      ("context_window" . 8192)
      ("max_output_tokens" . 2048)
      ("input_modalities" . #("text"))
      ("effort" ("supported_levels" . #("low" "max" "unknown")))
      ("headers" ("X-Test" . "remote"))
      ("api" . "bad")
      ("baseUrl" . "bad")
      ("compat" ("thinkingFormat" . "bad"))
      ("api_capabilities" ("api" . "bad")))
  ) ;append
) ;define

(define (models dir)
  (pi-user-provider-models dir ds)
) ;define

(define (ids dir)
  (map (lambda (m) (json-ref m "id")) (models dir))
) ;define

(define (sync dir)
  (%sync-provider! dir '((provider . "google")) ds 'api-key)
) ;define

(define (save! dir key)
  (path-write-text (path-join dir "auth.json")
    (json->string
      `(("deepseek" ("type" . "api_key") ("key" . ,key)))
    ) ;json->string
  ) ;path-write-text
) ;define
(with-temp-dir
  (lambda (dir)
    (define auth (path-join dir "auth.json"))
    (define old (path-join dir "models/deepseek/old.json"))
    (define calls '())
    (define status 200)
    (define reply (body))
    (define (get url key)
      (set! calls (cons (list url key) calls))
      (cons status reply)
    ) ;define
    (define (unavailable!)
      (check-false (%catalog-kind ds dir))
      (check-catch 'catalog-error (sync dir))
      (check calls => '())
    ) ;define
    (path-mkdir (path-parent old) :parents #t)
    (path-write-text old "{\"id\":\"old\"}")
    (path-mkdir (path-join dir ".claude"))
    (path-write-text (path-join dir ".claude/settings.json.deepseek")
      "{\"env\":{\"ANTHROPIC_AUTH_TOKEN\":\"other\"}}"
    ) ;path-write-text
    (path-write-text (path-join dir ".deepseek.json") "{\"api_key\":\"other\"}")
    (putenv "HOME" dir)
    (putenv "ANTHROPIC_AUTH_TOKEN" "other")
    (parameterize ((%deepseek-http get))
      (unavailable!)
      (putenv "DEEPSEEK_API_KEY" "env-only")
      (unavailable!)
      (for-each (lambda (k) (save! dir k) (unavailable!))
        '("" "  " "${DEEPSEEK_API_KEY}" "!cmd")
      ) ;for-each
      (with-site dir
        (lambda (site)
          (path-write-text auth
            (json->string
              `(("deepseek"
                 ("type" . "oauth")
                 ("region" . ,site)
                 ("access" . "old")
                 ("refresh" . "fixture-refresh")))
            ) ;json->string
          ) ;path-write-text
          (unavailable!)
          (check-catch 'catalog-error (%sync-provider! dir '() ds 'oauth))
          (save! dir "stored")
          (check (%catalog-kind ds dir) => 'api-key)
          (check-false (%catalog-ready? dir ds 'oauth))
          (for-each
            (lambda (code)
              (set! status code)
              (set! reply "stored")
              (let ((msg (catch 'catalog-error (lambda () (sync dir) #f) (lambda (tag info) (car info)))
                    ) ;msg
                   ) ;
                (check-true (string? msg))
                (check-false (string-contains? msg "stored"))
              ) ;let
              (check-true (path-exists? old))
            ) ;lambda
            '(401 403)
          ) ;for-each
          (set! status 200)
          (set! reply (body (row "old")))
          (sync dir)
          (check calls => (make-list 3 '("https://api.deepseek.com/models"
                                         "stored")))
          (check-false (path-exists? (path-join dir "count")))
        ) ;lambda
      ) ;with-site
      (unsetenv "DEEPSEEK_API_KEY")
      (for-each (lambda (bad)
                  (set! reply bad)
                  (check-catch 'catalog-error (sync dir))
                  (check (ids dir) => '("old"))
                ) ;lambda
        (list "{\"data\":[]}"
          "{\"object\":\"list\"}"
          "{\"object\":\"list\",\"data\":{}}"
          "{\"object\":\"list\",\"data\":[],\"has_more\":true}"
          "{\"object\":\"list\",\"data\":[],\"total\":2}"
          "{\"object\":\"list\",\"data\":[],\"next_cursor\":\"more\"}"
          (body (row "x") (row "x"))
          (body (row "  "))
          (body (row "ok") '(("object" . "model") ("id" . "bad")))
          (body '(("id" . "bad") ("owned_by" . "owner")))
          (body (cons '("context_window" . -1) (row "bad")))
          (body (cons '("effort" . "bad") (row "bad")))
        ) ;list
      ) ;for-each
      (let ((stamp (%catalog-stamp dir ds)) (before calls))
        (parameterize
          ((%deepseek-http (lambda args (save! dir "replacement") (cons 200 (body)))))
          (check-catch 'catalog-error (sync dir))
        ) ;parameterize
        (check-catch 'catalog-error (%sync-provider! dir '() ds 'api-key stamp))
        (check calls => before)
        (check (ids dir) => '("old"))
      ) ;let
    ) ;parameterize
  ) ;lambda
) ;with-temp-dir

(with-temp-dir
  (lambda (dir)
    (define builtin (ids dir))
    (define root (path-join dir "models/deepseek"))
    (define legacy (path-join root "deepseek-v4-pro.json"))
    (define nested (path-join root "team/local/override.json"))
    (define keep (path-join root ".keep"))
    (define link (path-join root "alias.json"))
    (define bad (path-join root "bad.json"))
    (define wl (path-join dir "models/deepseek.json"))
    (define requests 0)
    (define (run . rows)
      (parameterize
        ((%deepseek-http (lambda args (set! requests (+ requests 1)) (cons 200 (apply body rows)))
         ) ;%deepseek-http
        ) ;
        (sync dir)
      ) ;parameterize
    ) ;define
    (save! dir "stored")
    (check-true (pair? builtin))
    (path-mkdir (path-parent nested) :parents #t)
    (path-write-text legacy
      (path-read-text (path-join test-root
                        "code/tests/fixtures/config/models/deepseek/deepseek-v4-pro.json"
                      ) ;path-join
      ) ;path-read-text
    ) ;path-write-text
    (path-write-text keep "notes")
    (path-write-text (path-join root "deepseek-v4-pro") "not a model")
    (unless (os-windows?)
      (let ((p (process-spawn (list "ln" "-s" (path->string keep) (path->string link)))))
        (check (process-wait p 5000) => 0)
        (process-close p)
      ) ;let
    ) ;unless
    (check (ids dir) => '("deepseek-v4-pro"))
    (check-false (pi-user-model-exists? dir ds "deepseek-flash"))
    (run (row "deepseek-v4-pro"))
    (check (json-ref (string->json (path-read-text legacy)) "id")
      =>
      "deepseek-v4-pro"
    ) ;check
    (path-unlink legacy)
    (check (ids dir) => builtin)
    (path-mkdir (path-parent nested) :parents #t :exist-ok #t)
    (path-write-text nested
      "{\"id\":\"team/x\",\"api\":\"custom\",\"baseUrl\":\"local\",\"compat\":{\"local\":true}}"
    ) ;path-write-text
    (path-write-text legacy "{}")
    (let ((before requests) (n 0))
      (parameterize
        ((%deepseek-replace! (lambda (tmp target) (set! n (+ n 1)) (and (= n 1) (%rename! tmp target)))
         ) ;%deepseek-replace!
        ) ;
        (check
          (cdr (assoc 'failed (run flash (row "team/x"))))
          =>
          "team/x"
        ) ;check
      ) ;parameterize
      (check-true (path-exists? legacy))
      (run flash (row "team/x"))
      (check requests => (+ before 2))
    ) ;let
    (check-false (path-exists? legacy))
    (check (ids dir) => '("deepseek-flash" "team/x"))
    (check-true (pi-user-model-exists? dir ds "team/x"))
    (check-false (pi-user-model-exists? dir ds "deepseek-v4-pro"))
    (let ((m (car (models dir))) (local (string->json (path-read-text nested))))
      (check (json-ref m "api") => "openai-completions")
      (check (json-ref m "baseUrl") => "https://api.deepseek.com")
      (check (json-ref m "compat" "thinkingFormat") => "deepseek")
      (check (json-ref m "name") => "Flash")
      (check (json-ref m "contextWindow") => 8192)
      (check (json-ref m "maxTokens") => 2048)
      (check (json-ref m "input") => #("text"))
      (check (pi-model-thinking-levels m) => '("off" "low" "max"))
      (check-false (json-contains-key? m "api_capabilities"))
      (check-false (pair? (json-ref m "headers")))
      (check-false
        (json-contains-key? (string->json (path-read-text (path-join root "Flash.json")))
          "headers"
        ) ;json-contains-key?
      ) ;check-false
      (check (json-ref local "name") => "team/x")
      (check (json-ref local "api") => "custom")
      (check (json-ref local "baseUrl") => "local")
      (check-true (json-ref local "compat" "local"))
    ) ;let
    (for-each
      (lambda (text)
        (path-write-text wl text)
        (check (ids dir) => '())
        (check (map (lambda (m) (json-ref m "enabled")) (pi-user-provider-model-list dir ds))
          =>
          '(#f #f)
        ) ;check
      ) ;lambda
      '("{\"models\":[\"deepseek-v4-pro\"]}"
        "{\"models\":[{\"id\":\"absent\"}]}")
    ) ;for-each
    (path-write-text bad "invalid")
    (check-catch 'catalog-error (run))
    (check-true (path-exists? nested))
    (path-unlink bad)
    (run)
    (check (path-read-text wl) => "{\"models\":[{\"id\":\"absent\"}]}")
    (path-unlink wl)
    (check (ids dir) => builtin)
    (check-false (path-exists? (path-join root "team")))
    (check (path-read-text keep) => "notes")
    (check (path-read-text (path-join root "deepseek-v4-pro")) => "not a model")
    (unless (os-windows?)
      (check (path-read-text link) => "notes")
    ) ;unless
  ) ;lambda
) ;with-temp-dir

(with-temp-dir
  (lambda (dir)
    (define auth (path-join dir "auth.json"))
    (define (file provider)
      (path-join dir "models" provider "shared.json")
    ) ;define
    (define (seed! p)
      (path-mkdir (path-parent (file p)) :parents #t :exist-ok #t)
      (path-write-text (file p) "{\"id\":\"shared\"}")
      (path-write-text (path-join dir "models" (string-append p ".json"))
        "{\"models\":[\"shared\"]}"
      ) ;path-write-text
    ) ;define
    (define providers '("gfcode-go-cn" "kimi-coding" "deepseek"))
    (define credentials
      "{\"deepseek\":{\"type\":\"api_key\",\"key\":\"ds\"},\"kimi-coding\":{\"type\":\"api_key\",\"key\":\"kimi\"},\"gfcode-go-cn\":{\"type\":\"oauth\",\"access\":\"go\"}}"
    ) ;define
    (path-write-text auth credentials)
    (check (%catalog-kind "gfcode-go-cn") => 'oauth)
    (for-each seed! providers)
    (for-each
      (lambda (target)
        (parameterize
          ((%kimi-http (lambda args (cons 200 "{\"data\":[]}")))
           (%deepseek-http (lambda args (cons 200 (body))))
          ) ;
          (%sync-provider! dir '() target 'api-key)
        ) ;parameterize
        (for-each
          (lambda (p)
            (check (path-exists? (file p)) => (not (equal? p target)))
            (check (path-read-text (path-join dir "models" (string-append p ".json")))
              =>
              "{\"models\":[\"shared\"]}"
            ) ;check
          ) ;lambda
          providers
        ) ;for-each
        (check (path-read-text auth) => credentials)
        (check-true (pair? (pi-user-provider-models dir target #f)))
        (seed! target)
      ) ;lambda
      '("kimi-coding" "deepseek")
    ) ;for-each
  ) ;lambda
) ;with-temp-dir

(with-temp-dir
  (lambda (dir)
    (define file (path-join dir "models/deepseek/Flash.json"))
    (define basic (row "deepseek-flash"))
    (define (run model)
      (parameterize
        ((%deepseek-http (lambda args (cons 200 (body model)))))
        (sync dir)
      ) ;parameterize
    ) ;define
    (define (read-model)
      (string->json (path-read-text file))
    ) ;define
    (save! dir "fixture")
    (run flash)
    (check-catalog-format file (lambda () (run flash)) "off")
    (let ((m (read-model)))
      (check (json-ref m "contextWindow") => 8192)
      (check (json-ref m "maxTokens") => 2048)
      (check (json-ref m "thinkingLevelMap" "low") => "low")
    ) ;let
    (path-write-text file
      "{\"id\":\"deepseek-flash\",\"contextWindow\":4096,\"maxTokens\":512,\"thinkingLevelMap\":{\"high\":null},\"headers\":{\"X-Test\":\"local\"},\"api\":\"custom\",\"compat\":{},\"baseUrl\":\"local\"}"
    ) ;path-write-text
    (check-catch 'catalog-error (run (json-set flash "context_window" -1)))
    (for-each
      (lambda (model)
        (run model)
        (let ((m (read-model)))
          (check (json-ref m "contextWindow") => 4096)
          (check (json-ref m "maxTokens") => 512)
          (check (json-ref m "thinkingLevelMap") => '(("high" . null)))
          (check (json-ref m "headers" "X-Test") => "local")
          (check (json-ref m "api") => "custom")
          (check (json-ref m "baseUrl") => "local")
          (check (json-ref m "compat") => '(()))
        ) ;let
      ) ;lambda
      (list flash basic)
    ) ;for-each
    (check (json-ref (read-model) "name") => "deepseek-flash")
    (path-write-text file "{\"id\":\"deepseek-flash\"}")
    (run basic)
    (for-each
      (lambda (k) (check-false (json-contains-key? (read-model) k)))
      '("contextWindow" "maxTokens" "thinkingLevelMap")
    ) ;for-each
  ) ;lambda
) ;with-temp-dir

(check-report)
