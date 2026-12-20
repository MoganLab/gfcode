;; pi-derive-request-model
;; 按指定供应商和模型重新派生请求配置，供普通切模与扩展临时覆盖共用。
;;
;; 语法
;; ----
;; (pi-derive-request-model cfg provider model-id [parsed])
;;
;; 参数
;; ----
;; cfg : 含 config-dir 和 models-store 的基础配置。
;; provider、model-id : 目标供应商和模型标识。
;; parsed : 可选的命令行参数，提供时跨供应商切换会执行 augment-pi-config。
;;
;; 返回值
;; ----
;; 新配置，按目标模型更新协议、认证、请求头、代理、元数据、思考能力与 OAuth 钩子。
;; 不修改基础配置，也不写入用户偏好。配置解析错误向调用方传播。

(import (scheme base)
  (liii check)
  (liii path)
  (liii tempfile)
  (liii shutil)
  (liii pi ai config model-metadata)
  (liii pi code config)
  (liii pi code config request-model)
  (liii pi code core extensions)
) ;import
(check-set-mode! 'report-failed)

(define dir (make-temp-dir "pi-request-model-" ""))

(define base
  (list (cons 'config-dir dir)
    '(provider . "google")
    '(model-id . "B")
    '(api-key . "B-key")
    '(headers ("x-test" . "B"))
    '(models-store ("stub"
                    ("api" . "openai-completions")
                    ("httpProxy" . "http://localhost:9999")
                    ("models" (("id" . "A") ("api" . "anthropic-messages")))))
  ) ;list
) ;define
(dynamic-wind (lambda ()
                (path-write-text (path-join dir "auth.json")
                  "{\"stub\":{\"type\":\"api_key\",\"key\":\"A-key\"}}"
                ) ;path-write-text
              ) ;lambda
  (lambda ()
    (let ((api (make-extension-api)))
      (register-config-augmenter! api
        (lambda (cfg parsed) (pi-cfg-set cfg 'augmented parsed))
      ) ;register-config-augmenter!
      (with-extension-registry api
        (lambda ()
          (let ((cfg (pi-derive-request-model base "stub" "A" '((plan . #t)))))
            (check (pi-cfg-ref cfg 'provider) => "stub")
            (check (pi-cfg-ref cfg 'model-id) => "A")
            (check (pi-cfg-ref cfg 'provider-api) => "anthropic-messages")
            (check (pi-cfg-ref cfg 'api-key) => "A-key")
            (check (pi-cfg-ref cfg 'headers) => '())
            (check (pi-cfg-ref cfg 'proxy-url) => "http://localhost:9999")
            (check (pi-model-metadata-id (pi-cfg-ref cfg 'model-meta)) => "A")
            (check (pi-cfg-ref cfg 'augmented) => '((plan . #t)))
            (check (pi-cfg-ref base 'api-key) => "B-key")
          ) ;let
        ) ;lambda
      ) ;with-extension-registry
    ) ;let
  ) ;lambda
  (lambda () (rmtree dir #t))
) ;dynamic-wind

(check-report)
