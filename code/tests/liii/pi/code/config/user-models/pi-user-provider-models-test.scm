;; pi-user-provider-models
;; 返回 provider 的可用模型列表，按 provider 文件中的 models 白名单过滤。
;;
;; 语法
;; ----
;; (pi-user-provider-models config-dir p-id)
;;
;; 参数
;; ----
;; config-dir : string
;; 用户配置目录。
;; p-id : string
;; provider id。
;;
;; 返回值
;; ----
;; list
;; 可用模型的 alist 列表。

(import (scheme base)
  (liii check)
  (liii path)
  (liii shutil)
  (liii pi code config user-models)
) ;import

(check-set-mode! 'report-failed)

(define FIXTURE
  (if (file-exists? "tools/pi/tests/fixtures/user-config")
    "tools/pi/tests/fixtures/user-config"
    "tests/fixtures/user-config"
  ) ;if
) ;define

;; models 白名单只留 k3.1-pro
(let ((models (pi-user-provider-models (string-append FIXTURE "/full") "kimi-coding"))
     ) ;
  (check (length models) => 1)
  (check (cdr (assoc "id" (car models))) => "k3.1-pro")
) ;let

;; 无白名单时使用内置目录全量
(check
  (> (length (pi-user-provider-models (string-append FIXTURE "/full") "google"))
    10
  ) ;>
  =>
  #t
) ;check

;; ollama 无白名单时返回内置模型列表
(let ((models (pi-user-provider-models (string-append FIXTURE "/full") "ollama")))
  (check-true (pair? models))
  (check (cdr (assoc "id" (car models))) => "qwen2.5-coder:latest")
) ;let

;; all-in-one 动态链式模型映射
(let ((tmp-dir (path->string (path-join (path-temp-dir) "pi-aio-prov-models-test"))))
  (when (file-exists? tmp-dir)
    (rmtree tmp-dir #t)
  ) ;when
  (path-mkdir tmp-dir :parents #t :exist-ok #t)
  (path-write-text (path->string (path-join tmp-dir "all-in-one.json"))
    "{\"provider\":\"all-in-one\",\"chains\":[{\"id\":\"coding-deep\",\"name\":\"深度链\",\"nodes\":[{\"provider\":\"p\",\"model\":\"m\"}]}]}"
  ) ;path-write-text
  (let ((models (pi-user-provider-models tmp-dir "all-in-one")))
    (check (length models) => 1)
    (check (cdr (assoc "id" (car models))) => "coding-deep")
    (check (cdr (assoc "provider" (car models))) => "all-in-one")
    (check (cdr (assoc "api" (car models))) => "all-in-one")
  ) ;let
  (rmtree tmp-dir #t)
) ;let

;; 内联白名单条目的 thinkingLevelMap 也可由同名模型文件覆盖。
(let ((tmp-dir (path->string (path-join (path-temp-dir) "pi-user-thinking-map-test")))
     ) ;
  (when (file-exists? tmp-dir)
    (rmtree tmp-dir #t)
  ) ;when
  (path-mkdir tmp-dir :parents #t :exist-ok #t)
  (path-mkdir (path->string (path-join tmp-dir "models" "test-prov"))
    :parents  #t
    :exist-ok #t
  ) ;path-mkdir
  (path-write-text (path->string (path-join tmp-dir "models" "test-prov.json"))
    "{\"name\":\"Test Prov\",\"baseUrl\":\"https://example.com/v1\",\"models\":[{\"id\":\"gpt-test\",\"reasoning\":true,\"thinkingLevelMap\":{\"low\":\"low\",\"high\":\"high\"}}]}"
  ) ;path-write-text
  (path-write-text (path->string (path-join tmp-dir "models" "test-prov" "gpt-test.json"))
    "{\"thinkingLevelMap\":{\"low\":\"low\",\"medium\":\"medium\",\"high\":\"high\",\"max\":\"max\"}}"
  ) ;path-write-text
  (let ((models (pi-user-provider-models tmp-dir "test-prov")))
    (check (length models) => 1)
    (let ((mapping (cdr (assoc "thinkingLevelMap" (car models)))))
      (check (pair? mapping) => #t)
      (check (cdr (assoc "max" mapping)) => "max")
    ) ;let
  ) ;let
  (rmtree tmp-dir #t)
) ;let

;; gfcode-go-cn 缺少 provider 文件时，两种枚举入口均使用当前 OAuth 站点的运行时端点。
(let ((tmp-dir (path->string (path-join (path-temp-dir) "pi-gfcode-runtime-fields-test"))
      ) ;tmp-dir
     ) ;
  (when (file-exists? tmp-dir)
    (rmtree tmp-dir #t)
  ) ;when
  (path-mkdir (path->string (path-join tmp-dir "models" "gfcode-go-cn"))
    :parents  #t
    :exist-ok #t
  ) ;path-mkdir
  (path-write-text (path->string (path-join tmp-dir "models/gfcode-go-cn/fixture-id.json"))
    "{\"id\":\"fixture-id\",\"api\":\"openai-completions\"}"
  ) ;path-write-text
  (let ((expected "https://liiistem.cn/gfcode"))
    (for-each
      (lambda (lookup)
        (check
          (cdr (assoc "baseUrl" (car (lookup tmp-dir "gfcode-go-cn"))))
          =>
          expected
        ) ;check
      ) ;lambda
      (list pi-user-provider-models pi-user-provider-model-list)
    ) ;for-each
  ) ;let
  (path-write-text (path-join tmp-dir "models/gfcode-go-cn.json")
    "{\"models\":[\"fixture-id\"]}"
  ) ;path-write-text
  (check
    (cdr (assoc "baseUrl" (car (pi-user-provider-models tmp-dir "gfcode-go-cn"))))
    =>
    "https://liiistem.cn/gfcode"
  ) ;check
  (path-write-text (path->string (path-join tmp-dir "models/gfcode-go-cn.json"))
    "{\"baseUrl\":\"http://127.0.0.1:8123/team/\",\"api\":\"legacy-api\",\"headers\":{\"X-Fixture\":\"yes\"}}"
  ) ;path-write-text
  (let ((entry (car (pi-user-provider-models tmp-dir "gfcode-go-cn"))))
    (check (cdr (assoc "baseUrl" entry)) => "http://127.0.0.1:8123/team/gfcode")
    (check (cdr (assoc "api" entry)) => "openai-completions")
    (check (cdr (assoc "headers" entry)) => '(("X-Fixture" . "yes")))
  ) ;let
  (path-write-text (path->string (path-join tmp-dir "models/gfcode-go-cn/fixture-id.json"))
    "{\"id\":\"fixture-id\",\"api\":\"openai-responses\",\"baseUrl\":\"https://legacy.example/v1/responses?key=keep\"}"
  ) ;path-write-text
  (check
    (cdr (assoc "baseUrl" (car (pi-user-provider-models tmp-dir "gfcode-go-cn"))))
    =>
    "https://legacy.example/v1/responses?key=keep"
  ) ;check
  (rmtree tmp-dir #t)
) ;let

;; 已知没有 entry：忽略磁盘上的自定义 provider 配置，不再查询它。
(for-each
  (lambda (lookup)
    (let ((dir (string-append FIXTURE "/full")))
      (check
        (cdr (assoc "baseUrl" (car (lookup dir "custom-kimi"))))
        =>
        "https://mirror.example.com/coding"
      ) ;check
      (check (assoc "baseUrl" (car (lookup dir "custom-kimi" #f))) => #f)
    ) ;let
  ) ;lambda
  (list pi-user-provider-models pi-user-provider-model-list)
) ;for-each

(check-report)
