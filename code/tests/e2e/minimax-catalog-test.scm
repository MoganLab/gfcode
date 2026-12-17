;; minimax-catalog
;; 验证已存 Key、完整列表、本地规格保留与各供应商的同步边界。
;; 语法
;; ----
;; gf test code/tests/e2e/minimax-catalog-test.scm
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
  (liii pi code config catalog writer)
) ;import
(load (if (file-exists? "tests/e2e/oauth-site-support.scm")
        "tests/e2e/oauth-site-support.scm"
        "code/tests/e2e/oauth-site-support.scm"
      ) ;if
) ;load
(check-set-mode! 'report-failed)

(define mm "minimax-cn")

(define url "https://api.minimaxi.com/anthropic/v1/models")

(define (row id)
  `(("id" . ,id) ("type" . "model"))
) ;define

(define (body . rows)
  (json->string `(("data" . ,(list->vector rows)) ("has_more" . false)))
) ;define

;; Anthropic 兼容端点只回身份字段；远端注入的路由、规格与思考字段一律不接受。

(define injected
  (append (row "MiniMax-Remote")
    '(("display_name" . "Remote")
      ("headers" ("X-Test" . "remote"))
      ("api" . "bad")
      ("baseUrl" . "bad")
      ("contextWindow" . 1)
      ("maxTokens" . 1)
      ("thinkingLevelMap" ("high" . "bad")))
  ) ;append
) ;define

(define (models dir)
  (pi-user-provider-models dir mm)
) ;define

(define (ids dir)
  (map (lambda (m) (json-ref m "id")) (models dir))
) ;define

(define (sync dir)
  (%sync-provider! dir '((provider . "google")) mm 'api-key)
) ;define

(define (save! dir key)
  (path-write-text (path-join dir "auth.json")
    (json->string
      `(("minimax-cn" ("type" . "api_key") ("key" . ,key)))
    ) ;json->string
  ) ;path-write-text
) ;define
(with-temp-dir
  (lambda (dir)
    (define auth (path-join dir "auth.json"))
    (define old (path-join dir "models/minimax-cn/old.json"))
    (define calls '())
    (define status 200)
    (define reply (body))
    (define (get got-url key)
      (check got-url => url)
      (set! calls (cons (list got-url key) calls))
      (cons status reply)
    ) ;define
    (define (unavailable!)
      (check-false (%catalog-kind mm dir))
      (check-catch 'catalog-error (sync dir))
      (check calls => '())
    ) ;define
    (path-mkdir (path-parent old) :parents #t)
    (path-write-text old "{\"id\":\"old\"}")
    (putenv "HOME" dir)
    (parameterize ((%minimax-http get))
      (unavailable!)
      (putenv "MINIMAX_CN_API_KEY" "env-only")
      (unavailable!)
      (putenv "MINIMAX_API_KEY" "env-shared")
      (unavailable!)
      (for-each (lambda (k) (save! dir k) (unavailable!))
        '("" "  " "${MINIMAX_CN_API_KEY}" "!cmd")
      ) ;for-each
      (with-site dir
        (lambda (site)
          (path-write-text auth
            (json->string
              `(("minimax-cn"
                 ("type" . "oauth")
                 ("region" . ,site)
                 ("access" . "old")
                 ("refresh" . "fixture-refresh")))
            ) ;json->string
          ) ;path-write-text
          (unavailable!)
          (check-catch 'catalog-error (%sync-provider! dir '() mm 'oauth))
          (save! dir "stored")
          (check (%catalog-kind mm dir) => 'api-key)
          (check-false (%catalog-ready? dir mm 'oauth))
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
      (unsetenv "MINIMAX_CN_API_KEY")
      (unsetenv "MINIMAX_API_KEY")
      (for-each (lambda (bad)
                  (set! reply bad)
                  (check-catch 'catalog-error (sync dir))
                  (check (ids dir) => '("old"))
                ) ;lambda
        (list "{\"data\":{}}"
          "{\"object\":\"list\"}"
          "{\"data\":[],\"has_more\":true}"
          "{\"data\":[],\"next_cursor\":\"more\"}"
          (body (row "x") (row "x"))
          (body (row "  "))
          (body (row "ok") '(("type" . "other") ("id" . "bad")))
          (body '(("id" . "bad")))
          (body '(("id" . "bad") ("type" . "other")))
        ) ;list
      ) ;for-each
      (let ((stamp (%catalog-stamp dir mm)) (before calls))
        (parameterize
          ((%minimax-http (lambda args (save! dir "replacement") (cons 200 (body)))))
          (check-catch 'catalog-error (sync dir))
        ) ;parameterize
        (check-catch 'catalog-error (%sync-provider! dir '() mm 'api-key stamp))
        (check calls => before)
        (check (ids dir) => '("old"))
      ) ;let
    ) ;parameterize
  ) ;lambda
) ;with-temp-dir

(with-temp-dir
  (lambda (dir)
    (define root (path-join dir "models/minimax-cn"))
    (define legacy (path-join root "MiniMax-M3.json"))
    (define nested (path-join root "team/local/override.json"))
    (define keep (path-join root ".keep"))
    (define link (path-join root "alias.json"))
    (define bad (path-join root "bad.json"))
    (define wl (path-join dir "models/minimax-cn.json"))
    (define requests 0)
    (define (run . rows)
      (parameterize
        ((%minimax-http (lambda args (set! requests (+ requests 1)) (cons 200 (apply body rows)))
         ) ;%minimax-http
        ) ;
        (sync dir)
      ) ;parameterize
    ) ;define
    (save! dir "stored")
    (check (ids dir) => '())
    (path-mkdir (path-parent nested) :parents #t)
    ;; 旧文件中的三项规格优先。
    (path-write-text legacy
      "{\"id\":\"MiniMax-M3\",\"contextWindow\":1048576,\"maxTokens\":512000,\"thinkingLevelMap\":{\"off\":\"off\",\"high\":\"high\"}}"
    ) ;path-write-text
    (path-write-text keep "notes")
    (path-write-text (path-join root "MiniMax-M3") "not a model")
    (unless (os-windows?)
      (let ((p (process-spawn (list "ln" "-s" (path->string keep) (path->string link)))))
        (check (process-wait p 5000) => 0)
        (process-close p)
      ) ;let
    ) ;unless
    (check (ids dir) => '("MiniMax-M3"))
    (check-false (pi-user-model-exists? dir mm "MiniMax-Remote"))
    (run (row "MiniMax-M3"))
    (check (json-ref (string->json (path-read-text legacy)) "id") => "MiniMax-M3")
    (path-unlink legacy)
    (check (ids dir) => '())
    (path-mkdir (path-parent nested) :parents #t :exist-ok #t)
    (path-write-text nested
      "{\"id\":\"team/x\",\"api\":\"custom\",\"baseUrl\":\"local\",\"compat\":{\"local\":true}}"
    ) ;path-write-text
    (path-write-text legacy "{}")
    (let ((before requests))
      (run injected (row "team/x"))
      (check requests => (+ before 1))
    ) ;let
    (check (ids dir) => '("MiniMax-Remote" "team/x"))
    (check-true (pi-user-model-exists? dir mm "team/x"))
    (check-false (pi-user-model-exists? dir mm "MiniMax-M3"))
    (let ((m (car (models dir))) (local (string->json (path-read-text nested))))
      (check (json-ref m "name") => "Remote")
      ;; 远端注入的路由与规格字段不进入合成结果（协议与地址由
      ;; 运行时 meta 层按 provider 默认值补齐，与 qwen 同步目录一致）
      (check-false (json-contains-key? m "api"))
      (check-false (json-contains-key? m "baseUrl"))
      (check (json-ref m "contextWindow") => 1000000)
      (check (json-ref m "maxTokens") => 262144)
      (check (pi-model-thinking-levels m) => '("low" "medium" "high" "xhigh"
                                               "max"))
      (check-false (pair? (json-ref m "headers")))
      (check-false
        (json-contains-key? (string->json (path-read-text (path-join root "Remote.json")))
          "headers"
        ) ;json-contains-key?
      ) ;check-false
      (check (json-ref local "name") => "team/x")
      (check-false (json-contains-key? local "api"))
      (check-false (json-contains-key? local "baseUrl"))
      (check (json-ref local "compat" "thinkingFormat") => "output_config.effort")
    ) ;let
    (for-each
      (lambda (text)
        (path-write-text wl text)
        (check (ids dir) => '())
        (check (map (lambda (m) (json-ref m "enabled")) (pi-user-provider-model-list dir mm))
          =>
          '(#f #f)
        ) ;check
      ) ;lambda
      '("{\"models\":[\"MiniMax-M3\"]}" "{\"models\":[{\"id\":\"absent\"}]}")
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
    (check (path-read-text (path-join root "MiniMax-M3")) => "not a model")
    (unless (os-windows?)
      (check (path-read-text link) => "notes")
    ) ;unless
  ) ;lambda
) ;with-temp-dir

;; 本地规格字段在重复同步中保留（merge protected keys）
(with-temp-dir
  (lambda (dir)
    (define root (path-join dir "models/minimax-cn"))
    (define file (path-join root "MiniMax-M3.json"))
    (save! dir "stored")
    (path-mkdir root :parents #t)
    (path-write-text file
      "{\"id\":\"MiniMax-M3\",\"contextWindow\":1048576,\"maxTokens\":512000,\"thinkingLevelMap\":{\"off\":\"off\",\"high\":\"high\"}}"
    ) ;path-write-text
    (parameterize
      ((%minimax-http
         (lambda args
           (cons 200
             (body
               (append (row "MiniMax-M3")
                 '(("display_name" . "MiniMax M3 Renamed")
                   ("contextWindow" . 1)
                   ("thinkingLevelMap" ("high" . "bad")))
               ) ;append
             ) ;body
           ) ;cons
         ) ;lambda
       ) ;%minimax-http
      ) ;
      (%sync-provider! dir '() mm 'api-key)
    ) ;parameterize
    (let ((m (string->json (path-read-text file))))
      (check (json-ref m "name") => "MiniMax M3 Renamed")
      (check (json-ref m "contextWindow") => 1048576)
      (check (json-ref m "maxTokens") => 512000)
      (check (json-ref m "thinkingLevelMap" "high") => "high")
    ) ;let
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
    (define providers (list "gfcode-go-cn" "kimi-coding" "deepseek" mm))
    (define credentials
      (string-append "{\"deepseek\":{\"type\":\"api_key\",\"key\":\"ds\"},"
        "\"kimi-coding\":{\"type\":\"api_key\",\"key\":\"kimi\"},"
        "\"minimax-cn\":{\"type\":\"api_key\",\"key\":\"sk-cp-fixture\"},"
        "\"gfcode-go-cn\":{\"type\":\"oauth\",\"access\":\"go\"}}"
      ) ;string-append
    ) ;define
    (path-write-text auth credentials)
    (for-each seed! providers)
    (for-each
      (lambda (target)
        (parameterize
          ((%kimi-http (lambda args (cons 200 "{\"data\":[]}")))
           (%deepseek-http (lambda args (cons 200 "{\"object\":\"list\",\"data\":[]}")))
           (%minimax-http (lambda args (cons 200 (body))))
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
      (list "kimi-coding" "deepseek" mm)
    ) ;for-each
  ) ;lambda
) ;with-temp-dir

;; 仅含 ID 的文件不补档位。同步后能力落盘，显式覆盖跨同步保留。
(with-temp-dir
  (lambda (dir)
    (define root (path-join dir "models/minimax-cn"))
    (define file (path-join root "MiniMax-M4.json"))
    (define levels '("low" "medium" "high" "xhigh" "max"))
    (define (reload)
      (parameterize
        ((%minimax-http (lambda args (cons 200 (body (row "MiniMax-M4"))))))
        (sync dir)
      ) ;parameterize
      (car (models dir))
    ) ;define
    (save! dir "stored")
    (path-mkdir root :parents #t)
    (path-write-text file "{\"id\":\"MiniMax-M4\"}")
    (check (pi-model-thinking-levels (car (models dir))) => '())
    (check (pi-model-thinking-levels (reload)) => levels)
    (let ((stored (string->json (path-read-text file))))
      (check (pi-model-thinking-levels stored) => levels)
      (check (json-ref stored "compat" "thinkingFormat") => "output_config.effort")
    ) ;let
    (check (pi-model-thinking-levels (car (pi-user-provider-model-list dir mm)))
      =>
      levels
    ) ;check
    (path-write-text file
      "{\"id\":\"MiniMax-M4\",\"thinkingLevelMap\":{\"high\":\"high\"}}"
    ) ;path-write-text
    (check (pi-model-thinking-levels (reload)) => '("high"))
    (path-write-text file
      "{\"id\":\"MiniMax-M4\",\"reasoning\":false,\"maxTokens\":4096}"
    ) ;path-write-text
    (let ((m (reload)))
      (check-true (pi-model-supports-reasoning? m))
      (check (json-ref m "maxTokens") => 4096)
      (check (json-ref m "contextWindow") => 1000000)
      (check (pi-model-thinking-levels m) => levels)
    ) ;let
    (let ((original "{\"id\":\"MiniMax-M4\",\"contextWindow\":4096}"))
      (path-write-text file original)
      (check-catch 'catalog-error (reload))
      (check (path-read-text file) => original)
    ) ;let
  ) ;lambda
) ;with-temp-dir

(check-report)
