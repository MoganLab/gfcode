;; kimi-catalog
;; 本地凭据探测不依赖当前聊天模型或进程中的 Key。
;; 语法
;; ----
;; gf test code/tests/e2e/kimi-catalog-test.scm
;; 参数
;; ----
;; 无；只读写临时凭据文件。
;; 返回值
;; ----
;; 只对已存的凭据类型返回真。
(import (scheme base)
  (liii tempfile)
  (liii time)
  (liii subprocess)
  (liii string)
  (liii path)
  (liii check)
  (liii json)
  (liii pi ai thinking)
  (liii pi code config user-models)
  (liii pi code config models-http-list kimi-coding)
  (liii pi code config model-catalog-sync)
) ;import
(load (if (file-exists? "tests/e2e/oauth-site-support.scm")
        "tests/e2e/oauth-site-support.scm"
        "code/tests/e2e/oauth-site-support.scm"
      ) ;if
) ;load
(load (fixture "catalog-format-support.scm"))
(check-set-mode! 'report-failed)
(with-temp-dir
  (lambda (dir)
    (define provider "kimi-coding")
    (define (ready? kind)
      (%catalog-ready? dir provider kind)
    ) ;define
    (define (save! entry)
      (path-write-text (path-join dir "auth.json")
        (string-append "{\"kimi-coding\":" entry "}")
      ) ;path-write-text
    ) ;define
    (define calls 0)
    (define (sync kind key body)
      (parameterize
        ((%kimi-http (lambda (url actual)
                       (set! calls (+ calls 1))
                       (check actual => key)
                       (check url => "https://api.kimi.com/coding/v1/models")
                       (cons 200 body)
                     ) ;lambda
         ) ;%kimi-http
        ) ;
        (%sync-provider! dir '() provider kind)
      ) ;parameterize
    ) ;define
    (define row
      "{\"data\":[{\"id\":\"team/a\",\"limit\":{\"context\":8192},\"reasoning\":{\"type\":\"only\",\"effort\":{\"valid\":[\"high\"]}},\"baseUrl\":\"untrusted\"}]}"
    ) ;define
    (define file (path-join dir "models/kimi-coding/team/a.json"))
    (check-catch 'catalog-error (sync 'api-key "" row))
    (check calls => 0)
    (check-false (ready? 'oauth))
    (check-false (ready? 'api-key))
    (save! "{\"type\":\"api_key\",\"key\":\"fixture-stored\"}")
    (check-true (ready? 'api-key))
    (path-mkdir (path-parent file) :parents #t)
    (path-write-text file "{\"baseUrl\":\"local\"}")
    (sync 'api-key "fixture-stored" row)
    (let ((m (car (pi-user-provider-models dir provider))))
      (check (json-ref m "id") => "team/a")
      (check (json-ref m "baseUrl") => "local")
      (check (pi-model-thinking-levels m) => '("high"))
    ) ;let
    (for-each
      (lambda (type valid expected)
        ;; 删除本地映射，单独验证各类远端映射的转换。
        (path-write-text file
          (json->string (json-drop (string->json (path-read-text file)) "thinkingLevelMap")
          ) ;json->string
        ) ;path-write-text
        (sync 'api-key
          "fixture-stored"
          (string-append "{\"data\":[{\"id\":\"team/a\",\"limit\":{\"context\":1},\"reasoning\":{\"type\":\""
            type "\",\"effort\":{\"valid\":[\"" valid "\"]}}}]}"
          ) ;string-append
        ) ;sync
        (check (pi-model-thinking-levels (car (pi-user-provider-models dir provider)))
          =>
          expected
        ) ;check
      ) ;lambda
      '("both" "none" "only")
      '("medium" "high" "unknown")
      '(("off" "medium") ("off") ())
    ) ;for-each
    (check-catch 'catalog-error
      (sync 'api-key "fixture-stored" "{\"data\":[],\"has_more\":true}")
    ) ;check-catch
    (check-catch 'catalog-error
      (sync 'api-key "fixture-stored" "{\"data\":[{\"id\":\"bad\"}]}")
    ) ;check-catch
    (let ((stamp (%catalog-stamp dir provider)))
      (save! "{\"type\":\"api_key\",\"key\":\"replaced\"}")
      (check-catch 'catalog-error (%sync-provider! dir '() provider 'api-key stamp))
    ) ;let
    (check-false (ready? 'oauth))
    (save! "{\"type\":\"oauth\",\"access\":\"fixture-access\",\"refresh\":\"fixture-refresh\",\"expires\":9999999999999}"
    ) ;save!
    (check-true (ready? 'oauth))
    (let ((bad (path-join (path-parent file) "bad.json")))
      (path-write-text bad "bad")
      (check-catch 'catalog-error (sync 'oauth "fixture-access" "{\"data\":[]}"))
      (check-true (path-exists? file))
      (path-unlink bad)
    ) ;let
    (let ((duplicate (path-join (path-parent file) "duplicate.json")))
      (path-write-text duplicate "{\"id\":\"team/a\"}")
      (check-catch 'catalog-error (sync 'oauth "fixture-access" "{\"data\":[]}"))
      (check-true (path-exists? file))
      (path-unlink duplicate)
    ) ;let
    (sync 'oauth "fixture-access" "{\"data\":[]}")
    (check-false (path-exists? file))
    (check calls => 9)
    (sync 'oauth
      "fixture-access"
      "{\"data\":[{\"id\":\"team/1\",\"display_name\":\"Kimi Pro\",\"limit\":{\"context\":1}},{\"id\":\"team/2\",\"display_name\":\"Kimi Pro\",\"limit\":{\"context\":2}},{\"id\":\"team/3\",\"limit\":{\"context\":3}}]}"
    ) ;sync
    (check
      (json-ref (string->json (path-read-text (path-join dir "models/kimi-coding/Kimi Pro.json"))
                ) ;string->json
        "id"
      ) ;json-ref
      =>
      "team/1"
    ) ;check
    (check (length (pi-user-provider-models dir provider)) => 3)
    (check-true (path-exists? (path-join dir "models/kimi-coding/team_3.json")))
    (check-false (ready? 'api-key))
  ) ;lambda
) ;with-temp-dir

(with-temp-dir
  (lambda (dir)
    (define count-path (path->string (path-join dir "token-posts")))
    (define stub
      (if (file-exists? "tests/stub_kimi_oauth_server.py")
        "tests/stub_kimi_oauth_server.py"
        "code/tests/stub_kimi_oauth_server.py"
      ) ;if
    ) ;define
    (define proc
      (process-spawn (list "python3" stub "refresh-ok" count-path) :stdout 'pipe)
    ) ;define
    (define host
      (string-append "http://127.0.0.1:"
        (string-trim-both (substring (process-read-line proc) 5))
      ) ;string-append
    ) ;define
    (define auth (path-join dir "auth.json"))
    (define* (oauth! (expiry "9999999999999"))
      (path-write-text auth
        (string-append "{\"kimi-coding\":{\"type\":\"oauth\",\"access\":\"old\",\"refresh\":\"r\",\"expires\":"
          expiry ",\"region\":\"" host "\"}}"
        ) ;string-append
      ) ;path-write-text
    ) ;define*
    (define (key!)
      (path-write-text auth
        "{\"kimi-coding\":{\"type\":\"api_key\",\"key\":\"local\"}}"
      ) ;path-write-text
    ) ;define
    (define (sync kind send)
      (parameterize ((%kimi-http send))
        (%sync-provider! dir '() "kimi-coding" kind)
      ) ;parameterize
    ) ;define
    (dynamic-wind (lambda () #f)
      (lambda ()
        (key!)
        (check-catch 'catalog-error (sync 'api-key (lambda args (cons 401 ""))))
        (oauth!)
        (check-catch 'catalog-error (sync 'oauth (lambda args (cons 403 ""))))
        (check-catch 'catalog-error (sync 'oauth (lambda args (key!) (cons 401 ""))))
        (check-false (file-exists? count-path))
        (oauth!)
        (let ((gets 0))
          (sync 'oauth
            (lambda (url token)
              (set! gets (+ gets 1))
              (if (= gets 1)
                (cons 401 "")
                (begin
                  (check token => "stub-access-token-2")
                  (cons 200 "{\"data\":[]}")
                ) ;begin
              ) ;if
            ) ;lambda
          ) ;sync
          (check gets => 2)
        ) ;let
        (check (path-read-text count-path) => "POST\n")
        (oauth! "1")
        (let ((children
                (map
                  (lambda (id)
                    (process-spawn (list (executable) (fixture "kimi-renew-client.scm") dir id)
                      :cwd test-root
                    ) ;process-spawn
                  ) ;lambda
                  '("a" "b")
                ) ;map
              ) ;children
             ) ;
          (dynamic-wind (lambda () #f)
            (lambda ()
              (let loop
                ((n 500))
                (unless (and (path-exists? (path-join dir "ready-a"))
                          (path-exists? (path-join dir "ready-b"))
                        ) ;and
                  (when (zero? n)
                    (error "Child did not reach refresh barrier")
                  ) ;when
                  (sleep 0.02)
                  (loop (- n 1))
                ) ;unless
              ) ;let
              (path-write-text (path-join dir "go") "1")
              (for-each (lambda (p) (check (process-wait p 10000) => 0)) children)
              (check (path-read-text count-path) => "POST\nPOST\n")
              (check (equal? (path-exists? (path-join dir "get-a"))
                       (path-exists? (path-join dir "get-b"))
                     ) ;equal?
                =>
                #f
              ) ;check
            ) ;lambda
            (lambda () (for-each stop-child children))
          ) ;dynamic-wind
        ) ;let
      ) ;lambda
      (lambda () (process-kill proc) (process-close proc))
    ) ;dynamic-wind
  ) ;lambda
) ;with-temp-dir

(with-temp-dir
  (lambda (dir)
    (define file (path-join dir "models/kimi-coding/First.json"))
    (define (read-model)
      (string->json (path-read-text file))
    ) ;define
    (define first
      "{\"data\":[{\"id\":\"team/a\",\"display_name\":\"First\",\"limit\":{\"context\":8192},\"modalities\":{\"input\":[\"text\"]},\"reasoning\":{\"type\":\"only\",\"effort\":{\"valid\":[\"high\"]}}}]}"
    ) ;define
    (define changed
      "{\"data\":[{\"id\":\"team/a\",\"display_name\":\"Next\",\"limit\":{\"context\":9999},\"reasoning\":{\"type\":\"none\"},\"api\":\"remote\",\"headers\":{},\"compat\":{},\"baseUrl\":\"remote\"}]}"
    ) ;define
    (define (sync kind text)
      (parameterize
        ((%kimi-http (lambda args (cons 200 text))))
        (%sync-provider! dir '() "kimi-coding" kind)
      ) ;parameterize
    ) ;define
    (define (initial!)
      (sync 'api-key first)
    ) ;define
    (path-write-text (path-join dir "auth.json")
      "{\"kimi-coding\":{\"type\":\"api_key\",\"key\":\"fixture\"}}"
    ) ;path-write-text
    (initial!)
    (check-false (json-contains-key? (read-model) "maxTokens"))
    (check-catalog-format file initial! "high")
    (path-write-text file
      "{\"id\":\"team/a\",\"contextWindow\":4096,\"maxTokens\":512,\"thinkingLevelMap\":{\"medium\":\"low\",\"max\":null},\"api\":\"local\"}"
    ) ;path-write-text
    (sync 'api-key changed)
    (check (json-ref (read-model) "maxTokens") => 512)
    (path-write-text (path-join dir "auth.json")
      "{\"kimi-coding\":{\"type\":\"oauth\",\"access\":\"fixture\",\"refresh\":\"stub\",\"expires\":9999999999999}}"
    ) ;path-write-text
    (sync 'oauth changed)
    (let ((m (read-model)))
      (check (json-ref m "name") => "Next")
      (check-false (json-ref m "reasoning"))
      (check (pi-model-thinking-levels m) => '())
      (check (json-ref m "api") => "local")
      (for-each (lambda (k) (check-false (json-contains-key? m k)))
        '("headers" "compat" "baseUrl")
      ) ;for-each
      (check (json-ref m "contextWindow") => 4096)
      (check (json-ref m "maxTokens") => 512)
      (check (json-ref m "thinkingLevelMap") => '(("medium" . "low")
                                                  ("max" . null)))
    ) ;let
  ) ;lambda
) ;with-temp-dir

(check-report)
