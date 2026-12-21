;; get-tool-definition execution-mode 路由
;; 普通内置工具默认 #f；扩展工具的 execution-mode 经注册表透传。
;; question 工具已剥离为独立 domain 扩展，其 'sequential 模式由
;; question domain 的扩展测试验证；此处只覆盖通用透传机制。
;;
;; 语法
;; ----
;; (get-tool-definition name)
;;
;; 参数
;; ----
;; name : string?，工具名。
;;
;; 返回值
;; ----
;; pi-tool-definition? 或 #f。read/bash 为 #f；注册的扩展工具保留声明的
;; execution-mode（如 'sequential）。

(import (liii check)
  (liii pi code core tools)
  (liii pi ai tools definition)
  (liii pi code core extensions)
) ;import

(check-set-mode! 'report-failed)

;; 1. 普通内置工具默认 #f（跟随全局配置）
(check (pi-tool-definition-execution-mode (get-tool-definition "read")) => #f)
(check (pi-tool-definition-execution-mode (get-tool-definition "bash")) => #f)

;; 2. 扩展工具声明 execution-mode 后经注册表透传
(let* ((api (make-extension-api))
       (tool (make-extension-tool-def "asker"
               "interactive ext tool"
               '((type . "object"))
               (lambda (args) "ok")
               :execution-mode 'sequential
             ) ;make-extension-tool-def
       ) ;tool
      ) ;
  (register-tool! api tool)
  (with-extension-registry api
    (lambda ()
      (let ((def (get-tool-definition "asker")))
        (check-true (pi-tool-definition? def))
        (check (pi-tool-definition-execution-mode def) => 'sequential)
      ) ;let
    ) ;lambda
  ) ;with-extension-registry
) ;let*

(check-report)
