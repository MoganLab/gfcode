;; deepseek-catalog
;; 虚拟终端执行真实登录、目录探测、同步、重载与 /model。
;; 语法
;; ----
;; gf test app/tests/gfcode/app/interactive/app-login/deepseek-catalog-test.scm
;; 参数
;; ----
;; 无；使用临时配置和可计数的假 GET。
;; 返回值
;; ----
;; 登录切换模型，手动同步保留选择。取消时不发请求。
(import (scheme base)
  (liii check)
  (liii go)
  (liii os)
  (liii string)
  (liii tempfile)
  (liii tui)
  (liii pi code cli args)
  (liii pi code config model-catalog-sync)
  (gfcode app interactive app)
  (gfcode app interactive app-login)
  (gfcode app interactive state)
  (gfcode app interactive worker)
) ;import
(check-set-mode! 'report-failed)
(with-temp-dir
  (lambda (dir)
    (putenv "GF_CONFIG_DIR" dir)
    (putenv "PI_CODING_AGENT_DIR" dir)
    (putenv "DEEPSEEK_API_KEY" "env-only")
    (define app
      (make-pi-app
        :terminal     (make-virtual-terminal :width 100 :height 40)
        :provider     "google"
        :model        "gemini-2.5-pro"
        :handler      (lambda args #t)
        :bash-handler (lambda args #t)
      ) ;make-pi-app
    ) ;define
    (define jobs (pi-app-jobs-chan app))
    (define gets 0)
    (define (get url key)
      (check url => "https://api.deepseek.com/models")
      (check key => "saved")
      (set! gets (+ gets 1))
      (cons 200
        "{\"object\":\"list\",\"data\":[{\"object\":\"model\",\"id\":\"catalog-test-id\",\"owned_by\":\"ds\"}]}"
      ) ;cons
    ) ;define
    (define (input key)
      (component-handle-input (pi-app-active-selector app) key)
    ) ;define
    (define (menu)
      (string-join (component-render (pi-app-active-selector app) 100) "\n")
    ) ;define
    (define (handle kind)
      (let ((job (chan-try-recv! jobs #f)))
        (check (car job) => kind)
        (unless (eq? kind 'reload_models)
          (check (caddr job) => "deepseek")
        ) ;unless
        (pi-worker-handle-job job
          (parse-pi-args '())
          `((provider . "google") (config-dir . ,dir))
          (vector #f)
          (pi-app-event-chan app)
          #f
        ) ;pi-worker-handle-job
        (pi-app-poll-events! app)
      ) ;let
    ) ;define
    (define (select!)
      (pi-app-submit-login! app "/login")
      (for-each input (string->list "deepseek"))
      (input 'enter)
      (handle 'catalog_probe)
      (check-true (string-contains? (menu) "API Key"))
      (check-false (string-contains? (menu) "OAuth"))
    ) ;define
    (define (finish! kind)
      (handle kind)
      (check-true
        (string-contains?
          (string-join (map strip-ansi (alt-screen-lines (pi-app-screen app))) "\n")
          "Model catalog synchronized"
        ) ;string-contains?
      ) ;check-true
      (handle 'reload_models)
    ) ;define
    (parameterize ((%deepseek-http get))
      (select!)
      (check-false (string-contains? (menu) "同步模型列表"))
      (input 'enter)
      (input 'escape)
      (check-false (chan-try-recv! jobs #f))
      (check gets => 0)
      (check (pi-app-provider app) => "google")
      (pi-app-submit-login! app "/login deepseek saved")
      (finish! 'login_catalog_sync)
      (check (pi-app-provider app) => "deepseek")
      (check (pi-app-model app) => "catalog-test-id")
      (check (list-ref (%pi-app-job-payload app "hello") 3) => "catalog-test-id")
      (check (chan-try-recv! jobs #f)
        =>
        '(session_state "model_change"
           (("provider" . "deepseek") ("modelId" . "catalog-test-id")))
      ) ;check
      ;; 模拟用户改选其他供应商后，仅同步 DeepSeek 目录。
      (%pi-app-provider-set! app "google")
      (%pi-app-model-set! app "gemini-2.5-pro")
      (select!)
      (check-true (string-contains? (menu) "同步模型列表"))
      (check gets => 1)
      (input 'down)
      (input 'enter)
      (finish! 'catalog_sync)
      (check-false (chan-try-recv! jobs #f))
      (check (pi-app-provider app) => "google")
      (check (pi-app-model app) => "gemini-2.5-pro")
      (check (getenv "DEEPSEEK_API_KEY") => "env-only")
      ;; 登录同步失败时，不能因已有缓存而切换当前供应商。
      (parameterize
        ((%deepseek-http (lambda args (cons 503 "unavailable"))))
        (pi-app-submit-login! app "/login deepseek saved")
        (handle 'login_catalog_sync)
        (handle 'reload_models)
        (check (pi-app-provider app) => "google")
        (check (pi-app-model app) => "gemini-2.5-pro")
        (check-false (chan-try-recv! jobs #f))
      ) ;parameterize
      (pi-app-submit! app "/model")
      (for-each input (string->list "catalog-test"))
      (check-true (string-contains? (menu) "catalog-test-id"))
      (check gets => 2)
    ) ;parameterize
  ) ;lambda
) ;with-temp-dir

(check-report)
