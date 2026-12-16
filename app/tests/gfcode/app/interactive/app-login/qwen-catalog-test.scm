;; qwen-catalog
;; 虚拟终端执行真实登录、目录探测、同步、重载与 /model。
;; 语法
;; ----
;; gf test app/tests/gfcode/app/interactive/app-login/qwen-catalog-test.scm
;; 参数
;; ----
;; 无；使用临时配置和可计数的假 GET。
;; 返回值
;; ----
;; 登录切换模型，手动同步不重复记录切换。取消时不发请求。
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
    (putenv "QWEN_TOKEN_PLAN_TEAM_CN_API_KEY" "env-only")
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
      (check url
        =>
        "https://token-plan.maas.qianwenaiapi.com/compatible-mode/v1/models"
      ) ;check
      (check key => "saved")
      (set! gets (+ gets 1))
      (cons 200
        "{\"object\":\"list\",\"data\":[{\"object\":\"model\",\"id\":\"catalog-test-id\",\"owned_by\":\"system\"}]}"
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
          (check (caddr job) => "qwen-token-plan-cn")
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
      (for-each input (string->list "qwen"))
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
      (when (eq? kind 'login_catalog_sync)
        (check (car (chan-try-recv! jobs '(missing))) => 'session_state)
      ) ;when
      (check-false (chan-try-recv! jobs #f))
      (check (pi-app-provider app) => "qwen-token-plan-cn")
      (check (pi-app-model app) => "catalog-test-id")
    ) ;define
    (parameterize ((%qwen-http get))
      (select!)
      (check-false (string-contains? (menu) "同步模型列表"))
      (input 'enter)
      (input 'escape)
      (check-false (chan-try-recv! jobs #f))
      (check gets => 0)
      (pi-app-submit-login! app "/login qwen-token-plan-cn saved")
      (finish! 'login_catalog_sync)
      (select!)
      (check-true (string-contains? (menu) "同步模型列表"))
      (check gets => 1)
      (input 'down)
      (input 'enter)
      (finish! 'catalog_sync)
      (check (getenv "QWEN_TOKEN_PLAN_TEAM_CN_API_KEY") => "env-only")
      (pi-app-submit! app "/model")
      (for-each input (string->list "catalog-test"))
      (check-true (string-contains? (menu) "catalog-test-id"))
      (check gets => 2)
    ) ;parameterize
  ) ;lambda
) ;with-temp-dir

(check-report)
