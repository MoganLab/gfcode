;; shared-catalog
;; 离线验证供应商凭据类型、提交顺序和只读文件目录来源。
;; 语法
;; ----
;; gf test code/tests/e2e/shared-catalog-test.scm
;; 参数
;; ----
;; 无；仅使用本地传输、临时目录和测试专用策略。
;; 返回值
;; ----
;; 失败不破坏旧目录；完整空批次与删除最后一个文件后目录保持为空。
(import (scheme base)
  (scheme file)
  (liii json)
  (liii path)
  (liii check)
  (liii tempfile)
  (liii os)
  (liii subprocess)
  (liii pi code config user-models)
  (liii pi code config model-catalog-sync)
  (liii pi code config catalog writer)
  (liii pi code config catalog credentials)
) ;import
(load (if (file-exists? "tests/e2e/oauth-site-support.scm")
        "tests/e2e/oauth-site-support.scm"
        "code/tests/e2e/oauth-site-support.scm"
      ) ;if
) ;load

(define (restart dir id)
  (let ((proc (process-spawn (list (executable) (fixture "shared-catalog-client.scm") dir id)
                :cwd test-root
              ) ;process-spawn
        ) ;proc
       ) ;
    (dynamic-wind (lambda () #f)
      (lambda () (check (process-wait proc 10000) => 0))
      (lambda () (stop-child proc))
    ) ;dynamic-wind
  ) ;let
) ;define
(check-set-mode! 'report-failed)
(with-temp-dir
  (lambda (dir)
    (define p "deepseek")
    (define q "kimi-coding")
    (define nested (path-join dir "models/deepseek/team/local/manual.json"))
    (define neighbor (path-join dir "models/kimi-coding/neighbor.json"))
    (define settings (path-join dir "models/deepseek.json"))
    (define (ids provider)
      (map (lambda (m) (json-ref m "id")) (pi-user-provider-models dir provider))
    ) ;define
    (define (run status rows)
      (%sync! dir
        (%catalog-context dir p 'api-key (%catalog-stamp dir p))
        p
        #f
        (lambda (models current?)
          (%write-models! dir
            p
            %stable-name
            (lambda args #t)
            current?
            models
            :complete? #t
          ) ;%write-models!
        ) ;lambda
        (lambda (url key)
          (check key => "test-secret")
          (cons status
            (json->string `(("object" . "list")
                            ("data"
                             . ,(vector-map (lambda (row)
                                              (append row
                                                '(("object" . "model")
                                                  ("owned_by" . "fixture"))))
                                  rows)))
            ) ;json->string
          ) ;cons
        ) ;lambda
      ) ;%sync!
    ) ;define
    (path-write-text (path-join dir "auth.json")
      "{\"deepseek\":{\"type\":\"api_key\",\"key\":\"test-secret\"}}"
    ) ;path-write-text
    (let ((other (ids q)))
      (check-catch 'catalog-error (run 401 #()))
      (check (ids p) => '())
      (check other => '())
      (path-mkdir (path-parent nested) :parents #t)
      (path-write-text nested "{\"id\":\"opaque/a\"}")
      (path-write-text (path-join (path-parent nested) "notes.txt") "keep")
      (check (ids p) => '("opaque/a"))
      (check (ids q) => other)
      (restart dir "opaque/a")
      (check-false (pi-user-model-exists? dir p "deepseek-flash"))
      (check-true (pi-user-model-exists? dir p "opaque/a"))
      (path-write-text settings "{\"models\":[\"missing\"]}")
      (check (ids p) => '())
      (check (json-ref (car (pi-user-provider-model-list dir p)) "enabled") => #f)
      (delete-file (path->string settings))
      (path-mkdir (path-parent neighbor) :parents #t)
      (path-write-text neighbor "{\"id\":\"other\"}")
      (unless (os-windows?)
        (let ((proc
                (process-spawn
                  (list "ln"
                    "-s"
                    (path->string neighbor)
                    (path->string (path-join (path-parent nested) "alias.json"))
                  ) ;list
                ) ;process-spawn
              ) ;proc
             ) ;
          (check (process-wait proc 5000) => 0)
          (process-close proc)
        ) ;let
      ) ;unless
      (check-catch 'catalog-error (run 401 #()))
      (check-catch 'catalog-error (run 200 #((("id" . "x")) (("id" . "x")))))
      (check (ids p) => '("opaque/a"))
      (run 200 #((("id" . "opaque/a") ("name" . "updated")) (("id" . "unsafe/id"))))
      (check (json-ref (string->json (path-read-text nested)) "name") => "updated")
      (check (ids q) => '("other"))
      (run 200 #())
      (check (ids p) => '())
      (check (ids q) => '("other"))
      (path-write-text nested "invalid")
      (check (catch #t (lambda () (ids p) #f) (lambda args #t)) => #t)
      (delete-file (path->string nested))
      (check (ids p) => '())
      (restart dir "")
      ;; Both roots use the real curl transport against one loopback fixture.
      (with-site dir
        (lambda (site)
          (for-each
            (lambda (provider)
              (%sync! dir
                (%context 'oauth
                  (lambda () "fixture-access-0")
                  (lambda (key) (lambda () #t))
                  #f
                ) ;%context
                "gfcode-go-cn"
                site
                (lambda (rows current?)
                  (%write-models! dir
                    provider
                    %stable-name
                    (lambda args #t)
                    current?
                    rows
                    :complete? #t
                  ) ;%write-models!
                ) ;lambda
                #f
              ) ;%sync!
            ) ;lambda
            (list p q)
          ) ;for-each
          (check (ids p) => '("fixture/id"))
          (check (ids q) => '("fixture/id"))
          (path-write-text (path-join dir "scenario") "unauthorized")
          (check-catch 'catalog-error
            (%sync! dir
              (%context 'oauth
                (lambda () "fixture-access-0")
                (lambda (key) (lambda () #t))
                #f
              ) ;%context
              "gfcode-go-cn"
              site
              (lambda args (error "unexpected commit"))
              #f
            ) ;%sync!
          ) ;check-catch
          (check (path-read-text (path-join dir "catalog-count")) => "3")
          (check (ids p) => '("fixture/id"))
        ) ;lambda
      ) ;with-site
    ) ;let
  ) ;lambda
) ;with-temp-dir

(with-temp-dir
  (lambda (dir)
    (define (file provider name)
      (path-join dir "models" provider name)
    ) ;define
    (define target (file "deepseek" "shared.json"))
    (define stale (file "deepseek" "other.json"))
    (define rows
      #((("id" . "Shared") ("name" . "New"))
        (("id" . "shared")
         ("name" . "Changed")
         ("maxTokens" . 16)
         ("input" . #("text" "image"))
         ("thinkingLevelMap" ("high" . "new")))
      ) ;#
    ) ;define
    (define (run p)
      (%write-models! dir
        p
        %display-name
        (lambda args #t)
        (lambda () #t)
        rows
        :complete? 'strict
      ) ;%write-models!
    ) ;define
    (path-mkdir (path-parent target) :parents #t)
    (path-write-text stale "{\"id\":\"gone\",\"contextWindow\":100}")
    (for-each
      (lambda (text)
        (path-write-text target text)
        (check-catch 'model-write-error (run "deepseek"))
        (check-false (path-exists? (file "deepseek" "New.json")))
        (check-true (path-exists? stale))
        (check (path-read-text target) => text)
      ) ;lambda
      '("{\"contextWindow\":8}" "{\"maxTokens\":0}" "{\"contextWindow\":2.5}"
        "{\"maxTokens\":null}" "{\"thinkingLevelMap\":[]}"
        "{\"thinkingLevelMap\":null}" "{\"thinkingLevelMap\":{\"high\":\"\"}}"
        "{\"thinkingLevelMap\":{\"max\":false}}")
    ) ;for-each
    (for-each
      (lambda (provider window)
        (let ((path (file provider "shared.json")))
          (path-mkdir (path-parent path) :parents #t :exist-ok #t)
          (path-write-text path
            (json->string `(("contextWindow" . ,window) ("thinkingLevelMap" ())))
          ) ;path-write-text
          (run provider)
          (let ((m (string->json (path-read-text path))))
            (check (json-ref m "contextWindow") => window)
            (check (json-ref m "thinkingLevelMap") => '(()))
            (check (json-ref m "input") => #("text" "image"))
          ) ;let
          (check-false
            (json-contains-key? (string->json (path-read-text (file provider "New.json")))
              "contextWindow"
            ) ;json-contains-key?
          ) ;check-false
        ) ;let
      ) ;lambda
      '("kimi-coding" "deepseek")
      '(32 64)
    ) ;for-each
    (check-false (path-exists? stale))
    (check
      (json-ref (string->json (path-read-text (file "kimi-coding" "shared.json")))
        "contextWindow"
      ) ;json-ref
      =>
      32
    ) ;check
  ) ;lambda
) ;with-temp-dir

(check-report)
