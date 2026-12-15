;; pi-settings-tool-execution
;; 获取全局设置中的工具批次执行模式（parallel / sequential）。
;;
;; 语法
;; ----
;; (pi-settings-tool-execution s)
;;
;; 参数
;; ----
;; s : pi-settings?，全局设置 record。
;;
;; 返回值
;; ----
;; symbol?，'parallel（默认）或 'sequential。
;; json->pi-settings 解析 "toolExecution" 字符串；非法取值回退 'parallel；
;; pi-settings->json 仅在 sequential 时输出 "toolExecution" 键。

(import (scheme base) (liii check) (liii json) (liii pi ai config settings))

(check-set-mode! 'report-failed)

;; 1. 默认 parallel
(check (pi-settings-tool-execution (pi-settings)) => 'parallel)

;; 2. 构造器关键字指定
(check (pi-settings-tool-execution (pi-settings :tool-execution 'sequential))
  =>
  'sequential
) ;check

;; 3. JSON 解析：sequential / parallel / 非法值回退
(check (pi-settings-tool-execution (json->pi-settings (string->json "{\"toolExecution\":\"sequential\"}"))
       ) ;pi-settings-tool-execution
  =>
  'sequential
) ;check
(check (pi-settings-tool-execution (json->pi-settings (string->json "{\"toolExecution\":\"parallel\"}"))
       ) ;pi-settings-tool-execution
  =>
  'parallel
) ;check
(check (pi-settings-tool-execution (json->pi-settings (string->json "{\"toolExecution\":\"bogus\"}"))
       ) ;pi-settings-tool-execution
  =>
  'parallel
) ;check
(check (pi-settings-tool-execution (json->pi-settings '())) => 'parallel)

;; 4. 序列化：默认省略键；sequential 输出并可往返还原
(let* ((par (pi-settings)) (seq (pi-settings :tool-execution 'sequential)))
  (check (assoc "toolExecution" (pi-settings->json par)) => #f)
  (check (cdr (assoc "toolExecution" (pi-settings->json seq))) => "sequential")
  (let ((rt (json->pi-settings (string->json (json->string (pi-settings->json seq))))))
    (check (pi-settings-tool-execution rt) => 'sequential)
  ) ;let
) ;let*

(check-report)
