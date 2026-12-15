;; pi-make-base-config
;; 把已解析的运行字段组装为 <pi-config>（resolve-pi-config 的组装段）。
;;
;; 语法
;; ----
;; (pi-make-base-config agent-dir config-dir provider provider-api
;;   api-key model-id meta models-store thinking-level
;;   cli-thinking-explicit? supports-thinking cli-proxy proxy-url
;;   tools settings headers gfsh? ext-emit)
;;
;; 参数
;; ----
;; settings : pi-settings? 或 #f，全局设置；提供 tool-execution 模式。
;; headers : alist，请求头。
;; gfsh? : boolean?，bash 是否经 gfsh 执行。
;; ext-emit : procedure? 或 #f，扩展事件桥。
;; 其余参数与 make-pi-config 同名字段一致。
;;
;; 返回值
;; ----
;; pi-config?，含 headers / gfsh 扩展键；tool-execution 取自 settings
;; （缺失时默认 'parallel）。

(import (scheme base)
  (liii check)
  (liii pi ai config settings)
  (liii pi code config base)
  (liii pi code config query)
) ;import

(check-set-mode! 'report-failed)

(define (make-base settings)
  (pi-make-base-config "/agent"
    "/config"
    "deepseek"
    #f
    "key"
    "m1"
    '()
    '()
    "medium"
    #f
    #t
    #f
    #f
    '("read" "bash")
    settings
    '(("X-Test" . "1"))
    #t
    #f
  ) ;pi-make-base-config
) ;define

;; 1. settings 缺失：tool-execution 默认 parallel，字段正常组装
(let ((cfg (make-base #f)))
  (check-true (pi-config? cfg))
  (check (pi-cfg-ref cfg 'provider) => "deepseek")
  (check (pi-cfg-ref cfg 'model-id) => "m1")
  (check (pi-cfg-ref cfg 'tools) => '("read" "bash"))
  (check (pi-cfg-ref cfg 'tool-execution) => 'parallel)
  (check (pi-cfg-ref cfg 'headers) => '(("X-Test" . "1")))
  (check (pi-cfg-ref cfg 'gfsh) => #t)
  (check-true (procedure? (pi-cfg-ref cfg 'tool-resolver)))
  (check-true (procedure? (pi-cfg-ref cfg 'execute-tool-call)))
) ;let

;; 2. settings 声明 sequential：透传到 tool-execution
(let ((cfg (make-base (pi-settings :tool-execution 'sequential))))
  (check (pi-cfg-ref cfg 'tool-execution) => 'sequential)
) ;let

;; 3. settings 默认（parallel）
(let ((cfg (make-base (pi-settings))))
  (check (pi-cfg-ref cfg 'tool-execution) => 'parallel)
) ;let

(check-report)
