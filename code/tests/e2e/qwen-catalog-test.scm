;; qwen-catalog
;; 验证已存 Key、完整列表、文件优先与各供应商的同步边界。
;; 语法
;; ----
;; gf test code/tests/e2e/qwen-catalog-test.scm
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
  (liii pi ai api openai-completions thinking)
  (liii pi code config user-models)
  (liii pi code config model-catalog-sync)
  (liii pi code config catalog writer)
) ;import
(load (if (file-exists? "tests/e2e/oauth-site-support.scm")
        "tests/e2e/oauth-site-support.scm"
        "code/tests/e2e/oauth-site-support.scm"
      ) ;if
) ;load
(check-set-mode! 'report-failed)

(define qp "qwen-token-plan-cn")

(define url
  "https://token-plan.maas.qianwenaiapi.com/compatible-mode/v1/models"
) ;define

(define (row id)
  `(("id" . ,id) ("object" . "model") ("owned_by" . "system"))
) ;define

(define (body . rows)
  (json->string `(("object" . "list") ("data" . ,(list->vector rows))))
) ;define

;; DashScope 只回身份字段；远端注入的路由与请求头一律不接受。

(define injected
  (append (row "qwen-remote")
    '(("name" . "Remote")
      ("headers" ("X-Test" . "remote"))
      ("api" . "bad")
      ("baseUrl" . "bad")
      ("compat" ("thinkingFormat" . "bad"))
      ("context_window" . 1)
      ("api_capabilities" ("api" . "bad")))
  ) ;append
) ;define

(define (models dir)
  (pi-user-provider-models dir qp)
) ;define

(define (ids dir)
  (map (lambda (m) (json-ref m "id")) (models dir))
) ;define

(define (sync dir)
  (%sync-provider! dir '((provider . "google")) qp 'api-key)
) ;define

(define (save! dir key)
  (path-write-text (path-join dir "auth.json")
    (json->string
      `(("qwen-token-plan-cn" ("type" . "api_key") ("key" . ,key)))
    ) ;json->string
  ) ;path-write-text
) ;define
(with-temp-dir
  (lambda (dir)
    (define auth (path-join dir "auth.json"))
    (define old (path-join dir "models/qwen-token-plan-cn/old.json"))
    (define calls '())
    (define status 200)
    (define reply (body))
    (define (get got-url key)
      (check got-url => url)
      (set! calls (cons (list got-url key) calls))
      (cons status reply)
    ) ;define
    (define (unavailable!)
      (check-false (%catalog-kind qp dir))
      (check-catch 'catalog-error (sync dir))
      (check calls => '())
    ) ;define
    (path-mkdir (path-parent old) :parents #t)
    (path-write-text old "{\"id\":\"old\"}")
    (putenv "HOME" dir)
    (parameterize ((%qwen-http get))
      (unavailable!)
      (putenv "QWEN_TOKEN_PLAN_TEAM_CN_API_KEY" "env-only")
      (unavailable!)
      (putenv "QWEN_TOKEN_PLAN_CN_API_KEY" "env-shared")
      (unavailable!)
      (for-each (lambda (k) (save! dir k) (unavailable!))
        '("" "  " "${QWEN_TOKEN_PLAN_CN_API_KEY}" "!cmd")
      ) ;for-each
      (with-site dir
        (lambda (site)
          (path-write-text auth
            (json->string
              `(("qwen-token-plan-cn"
                 ("type" . "oauth")
                 ("region" . ,site)
                 ("access" . "old")
                 ("refresh" . "fixture-refresh")))
            ) ;json->string
          ) ;path-write-text
          (unavailable!)
          (check-catch 'catalog-error (%sync-provider! dir '() qp 'oauth))
          (save! dir "stored")
          (check (%catalog-kind qp dir) => 'api-key)
          (check-false (%catalog-ready? dir qp 'oauth))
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
          (check calls => (make-list 3 (list url "stored")))
          (check-false (path-exists? (path-join dir "count")))
        ) ;lambda
      ) ;with-site
      (unsetenv "QWEN_TOKEN_PLAN_TEAM_CN_API_KEY")
      (unsetenv "QWEN_TOKEN_PLAN_CN_API_KEY")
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
        ) ;list
      ) ;for-each
      (let ((stamp (%catalog-stamp dir qp)) (before calls))
        (parameterize
          ((%qwen-http (lambda args (save! dir "replacement") (cons 200 (body)))))
          (check-catch 'catalog-error (sync dir))
        ) ;parameterize
        (check-catch 'catalog-error (%sync-provider! dir '() qp 'api-key stamp))
        (check calls => before)
        (check (ids dir) => '("old"))
      ) ;let
    ) ;parameterize
  ) ;lambda
) ;with-temp-dir

(with-temp-dir
  (lambda (dir)
    (define root (path-join dir "models/qwen-token-plan-cn"))
    (define legacy (path-join root "qwen3.8-max.json"))
    (define nested (path-join root "team/local/override.json"))
    (define keep (path-join root ".keep"))
    (define link (path-join root "alias.json"))
    (define bad (path-join root "bad.json"))
    (define wl (path-join dir "models/qwen-token-plan-cn.json"))
    (define requests 0)
    (define (run . rows)
      (parameterize
        ((%qwen-http (lambda args (set! requests (+ requests 1)) (cons 200 (apply body rows)))
         ) ;%qwen-http
        ) ;
        (sync dir)
      ) ;parameterize
    ) ;define
    (save! dir "stored")
    (check (ids dir) => '())
    (path-mkdir (path-parent nested) :parents #t)
    (path-write-text legacy "{\"id\":\"qwen3.8-max\"}")
    (path-write-text keep "notes")
    (path-write-text (path-join root "qwen3.8-max") "not a model")
    (unless (os-windows?)
      (let ((p (process-spawn (list "ln" "-s" (path->string keep) (path->string link)))))
        (check (process-wait p 5000) => 0)
        (process-close p)
      ) ;let
    ) ;unless
    (check (ids dir) => '("qwen3.8-max"))
    (check (pi-model-thinking-levels (car (models dir))) => '())
    (check-false (pi-user-model-exists? dir qp "qwen-remote"))
    (run (row "qwen3.8-max"))
    (check (json-ref (string->json (path-read-text legacy)) "id") => "qwen3.8-max")
    (check (pi-model-thinking-levels (string->json (path-read-text legacy)))
      =>
      '("off" "low" "medium" "xhigh")
    ) ;check
    (path-unlink legacy)
    (check (ids dir) => '())
    (path-mkdir (path-parent nested) :parents #t :exist-ok #t)
    (path-write-text nested
      "{\"id\":\"team/x\",\"api\":\"custom\",\"baseUrl\":\"local\",\"compat\":{\"local\":true}}"
    ) ;path-write-text
    (path-write-text legacy "{}")
    (let ((before requests) (n 0))
      (parameterize
        ((%qwen-replace! (lambda (tmp target) (set! n (+ n 1)) (and (= n 1) (%rename! tmp target)))
         ) ;%qwen-replace!
        ) ;
        (check
          (cdr (assoc 'failed (run injected (row "team/x"))))
          =>
          "team/x"
        ) ;check
      ) ;parameterize
      (check-true (path-exists? legacy))
      (run injected (row "team/x"))
      (check requests => (+ before 2))
    ) ;let
    (check-false (path-exists? legacy))
    (check (ids dir) => '("qwen-remote" "team/x"))
    (check-true (pi-user-model-exists? dir qp "team/x"))
    (check-false (pi-user-model-exists? dir qp "qwen3.8-max"))
    (let ((m (car (models dir))) (local (string->json (path-read-text nested))))
      (check (json-ref m "api") => "openai-completions")
      (check (json-ref m "baseUrl")
        =>
        "https://token-plan.maas.qianwenaiapi.com/compatible-mode/v1"
      ) ;check
      (check (json-ref m "compat" "thinkingFormat") => "qwen")
      (check (json-ref m "name") => "Remote")
      (check-false (json-contains-key? m "contextWindow"))
      (check-false (json-contains-key? m "api_capabilities"))
      (check-false (pair? (json-ref m "headers")))
      (check-false
        (json-contains-key? (string->json (path-read-text (path-join root "Remote.json")))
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
        (check (map (lambda (m) (json-ref m "enabled")) (pi-user-provider-model-list dir qp))
          =>
          '(#f #f)
        ) ;check
      ) ;lambda
      '("{\"models\":[\"qwen3.8-max\"]}" "{\"models\":[{\"id\":\"absent\"}]}")
    ) ;for-each
    (path-write-text bad "invalid")
    (check-catch 'catalog-error (run))
    (check-true (path-exists? nested))
    (path-unlink bad)
    (run)
    (check (path-read-text wl) => "{\"models\":[{\"id\":\"absent\"}]}")
    (path-unlink wl)
    (check (ids dir) => '())
    (check-false (path-exists? (path-join root "team")))
    (check (path-read-text keep) => "notes")
    (check (path-read-text (path-join root "qwen3.8-max")) => "not a model")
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
    (define providers (list "gfcode-go-cn" "kimi-coding" "deepseek" qp))
    (define credentials
      (string-append "{\"deepseek\":{\"type\":\"api_key\",\"key\":\"ds\"},"
        "\"kimi-coding\":{\"type\":\"api_key\",\"key\":\"kimi\"},"
        "\"qwen-token-plan-cn\":{\"type\":\"api_key\",\"key\":\"qwen\"},"
        "\"gfcode-go-cn\":{\"type\":\"oauth\",\"access\":\"go\"}}"
      ) ;string-append
    ) ;define
    (path-write-text auth credentials)
    (check (%catalog-kind "gfcode-go-cn") => 'oauth)
    (for-each seed! providers)
    (for-each
      (lambda (target)
        (parameterize
          ((%kimi-http (lambda args (cons 200 "{\"data\":[]}")))
           (%deepseek-http (lambda args (cons 200 (body))))
           (%qwen-http (lambda args (cons 200 (body))))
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
        (check (pi-user-provider-models dir target #f) => '())
        (seed! target)
      ) ;lambda
      (list "kimi-coding" "deepseek" qp)
    ) ;for-each
  ) ;lambda
) ;with-temp-dir

;; 按模型的实际档位生成请求，其他厂商的模型不继承千问档位。
(with-temp-dir
  (lambda (dir)
    (define (get . args)
      (cons 200
        (body (row "qwen3.8-max") (row "qwen3.8-flash") (row "qwen4-max") (row "other"))
      ) ;cons
    ) ;define
    (save! dir "stored")
    (parameterize ((%qwen-http get))
      (sync dir)
    ) ;parameterize
    (check (length (models dir)) => 4)
    (for-each
      (lambda (m)
        (let ((id (json-ref m "id")))
          (if (equal? id "other")
            (check (pi-model-thinking-levels m) => '())
            (let ((mid (if (equal? id "qwen4-max") "high" "medium")))
              (check (pi-model-thinking-levels m) => (list "off" "low" mid "xhigh"))
              (check (openai-thinking-request-params m mid)
                =>
                `(("enable_thinking" . #t) ("reasoning_effort" . ,mid))
              ) ;check
              (check (openai-thinking-request-params m "off") => '(("enable_thinking"
                                                                    . #f)))
            ) ;let
          ) ;if
        ) ;let
      ) ;lambda
      (models dir)
    ) ;for-each
  ) ;lambda
) ;with-temp-dir

(check-report)
