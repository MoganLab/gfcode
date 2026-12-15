;; catalog-availability
;; 验证同步供应商空目录不回退内置模型，并给出登录同步错误提示。
;; 语法
;; ----
;; gf test code/tests/liii/pi/code/config/catalog-availability-test.scm
;; 参数
;; ----
;; 无，使用隔离的模型目录，不需要网络或真实凭据。
;; 返回值
;; ----
;; 同步供应商没有内置模型。缺失默认文件时交互界面可启动，未切换前拒绝请求。
;; 非交互和显式路由仍报 pi-config-error，提示登录或直接同步。
(import (scheme base)
  (liii check)
  (liii json)
  (liii path)
  (liii string)
  (liii tempfile)
  (liii pi ai providers registry)
  (liii pi code cli args)
  (liii pi code config)
  (liii pi code config model-catalog-sync)
  (liii pi code config user-models)
) ;import
(check-set-mode! 'report-failed)

(define (resolve dir args)
  (resolve-pi-config (parse-pi-args args)
    `(("PI_CODING_AGENT_DIR" . ,(path->string (path dir))))
  ) ;resolve-pi-config
) ;define

(define (failure dir args)
  (catch 'pi-config-error
    (lambda () (resolve dir args) "")
    (lambda (tag info) (car info))
  ) ;catch
) ;define

(define (check-provider p id method)
  (with-temp-dir
    (lambda (dir)
      (define root (path-join dir "models" p))
      (define file (path-join root "manual.json"))
      (define args (list "--provider" p "--model" id))
      (define (models)
        (pi-user-provider-models dir p)
      ) ;define
      (check-true (and (%catalog-kind p) #t))
      (check (pi-provider-builtin-models p) => '())
      (check (models) => '())
      (path-mkdir root :parents #t)
      (path-write-text file (json->string `(("id" . ,id) ("maxTokens" . 321))))
      (path-write-text (path-join dir "models" (string-append p ".json"))
        (json->string `(("models" . ,(vector id))))
      ) ;path-write-text
      (path-write-text (path-join dir "models/providers.json")
        (json->string (vector p))
      ) ;path-write-text
      (check (length (models)) => 1)
      (check (json-ref (car (models)) "maxTokens") => 321)
      (check-false (assoc "contextWindow" (car (models))))
      (check (pi-cfg-ref (resolve dir (list "--provider" p)) 'model-id) => id)
      (path-write-text (path-join dir "settings.json")
        (json->string `(("defaultProvider" . ,p) ("defaultModel" . ,id)))
      ) ;path-write-text
      (check (pi-cfg-ref (resolve dir '()) 'model-id) => id)
      (path-unlink file)
      ;; 只给 provider 时也必须尊重用户配置，不能改投其他模型。
      (path-write-text file "{\"id\":\"another\"}")
      (path-write-text (path-join dir "models" (string-append p ".json"))
        "{\"models\":[\"another\"]}"
      ) ;path-write-text
      (let ((msg (failure dir (list "--provider" p))))
        (check-true (string-contains? msg id))
        (check-true (string-contains? msg p))
        (check-true (string-contains? msg "/login"))
      ) ;let
      (path-unlink file)
      (check (models) => '())
      (check (pi-user-provider-model-list dir p) => '())
      (check-false (pi-user-model-exists? dir p id))
      (let* ((env `(("PI_CODING_AGENT_DIR" . ,dir)))
             (cfg (resolve-pi-config (parse-pi-args '()) env :tui? #t))
            ) ;
        (check (pi-cfg-ref cfg 'provider) => p)
        (check (pi-cfg-ref cfg 'model-id) => "")
        (check (pi-cfg-ref cfg 'missing-default-model) => id)
        (check-catch 'pi-config-error (%assert-request-model! cfg))
        (check-catch 'pi-config-error
          (resolve-pi-config (parse-pi-args args) env :tui? #t)
        ) ;check-catch
      ) ;let*
      (for-each (lambda (msg)
                  (check-true (string-contains? msg id))
                  (check-true (string-contains? msg p))
                  (check-true (string-contains? msg "/login"))
                  (check-true (string-contains? msg method))
                  (check-true (string-contains? msg "or select \"同步模型列表\""))
                  (check-false (string-contains? msg "--list-models"))
                  (check-false (string-contains? msg "add a model file"))
                ) ;lambda
        (list (failure dir '()) (failure dir args))
      ) ;for-each
    ) ;lambda
  ) ;with-temp-dir
) ;define

(check-provider "gfcode-go-cn" "zai-org/glm-5.2-maas" "OAuth")
(check-provider "kimi-coding" "k3" "Kimi Code (OAuth)")
(check-provider "deepseek" "deepseek-flash" "API Key")
(check-provider "qwen-token-plan-cn" "qwen3.8-max" "API Key")
(with-temp-dir
  (lambda (dir)
    (check-true (string-contains? (failure dir '("--provider" "custom" "--model"
                                                 "missing"))
                  "add a model file"
                ) ;string-contains?
    ) ;check-true
  ) ;lambda
) ;with-temp-dir

(check-report)
