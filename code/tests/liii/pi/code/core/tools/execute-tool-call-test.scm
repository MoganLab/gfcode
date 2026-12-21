;; execute-tool-call
;; 核心工具执行分发：按工具名解析定义并执行，未注册工具返回错误结果。
;; 工具自身的执行行为由各 domain 测试覆盖；此处只验证核心分发与异常收敛。
;;
;; 语法
;; ----
;; (execute-tool-call name args . opts)
;;
;; 参数
;; ----
;; name：工具名；args：工具参数；opts：含 :config 的选项。
;;
;; 返回值
;; ----
;; pi-tool-result?；未注册工具为错误结果，注册工具透传执行返回值。

(import (scheme base)
  (liii check)
  (liii pi code core tools)
  (liii pi code core extensions)
  (liii pi ai tools result)
) ;import

(check-set-mode! 'report-failed)

;; 1. 未注册工具返回错误结果，不抛异常
(let ((res (execute-tool-call "no_such_tool" #())))
  (check-true (pi-tool-result? res))
  (check (pi-tool-result-is-error res) => #t)
) ;let

;; 2. 注册扩展工具后核心分发并透传执行结果
(let* ((api (make-extension-api))
       (tool (make-extension-tool-def "echo"
               "echo back"
               '((type . "object"))
               (lambda (args) (pi-tool-result "ok" #f))
             ) ;make-extension-tool-def
       ) ;tool
      ) ;
  (register-tool! api tool)
  (with-extension-registry api
    (lambda ()
      (let ((res (execute-tool-call "echo" #())))
        (check-true (pi-tool-result? res))
        (check (pi-tool-result-is-error res) => #f)
      ) ;let
    ) ;lambda
  ) ;with-extension-registry
) ;let*

;; 3. 工具执行抛错时核心收敛为错误结果，不中断调用方
(let* ((api (make-extension-api))
       (tool (make-extension-tool-def "boom"
               "always fails"
               '((type . "object"))
               (lambda (args) (error 'boom "exec failed"))
             ) ;make-extension-tool-def
       ) ;tool
      ) ;
  (register-tool! api tool)
  (with-extension-registry api
    (lambda ()
      (let ((res (execute-tool-call "boom" #())))
        (check-true (pi-tool-result? res))
        (check (pi-tool-result-is-error res) => #t)
      ) ;let
    ) ;lambda
  ) ;with-extension-registry
) ;let*

(check-report)
