;; dispatch-pi-with-config
;; 使用调用方提供的已解析配置分发到本地流程或 Agent 流程。
;;
;; 语法
;; ----
;; (dispatch-pi-with-config parsed cfg mode initial-msg rest-msgs)
;;
;; 参数
;; ----
;; parsed : list
;; 命令行解析后的参数。
;; cfg : alist | <pi-config>
;; 已解析并注入运行时参数的配置，原样传给命中的流程。
;; mode : symbol
;; 运行模式，如 'print。
;; initial-msg : string
;; 初始用户消息。
;; rest-msgs : list
;; 后续消息列表。
;;
;; 返回值
;; ----
;; any
;; 匹配流程的执行结果。

(import (liii check)
  (liii pi code cli args)
  (liii pi code modes)
  (liii pi code core extensions)
) ;import

(check-set-mode! 'report-failed)

(let* ((reg (make-extension-registry))
       (seen-cfg #f)
       (seen-mode #f)
       (flow (make-extension-flow-def 'test-config-flow
               (lambda (parsed) (pi-args-ref parsed 'config-probe))
               (lambda (parsed cfg mode initial-msg)
                 (set! seen-cfg cfg)
                 (set! seen-mode mode)
                 789
               ) ;lambda
               :local? #t
             ) ;make-extension-flow-def
       ) ;flow
      ) ;
  (register-flag! reg
    (make-extension-flag-def "--config-probe" "Config probe" :key 'config-probe)
  ) ;register-flag!
  (register-flow! reg flow)
  (with-extension-registry reg
    (lambda ()
      (let ((cfg '((gfcode-version . "2026.12.28")))
            (parsed (parse-pi-args '("--config-probe")))
           ) ;
        (check (dispatch-pi-with-config parsed cfg 'print "hello" '()) => 789)
        (check seen-cfg => cfg)
        (check seen-mode => 'print)
      ) ;let
    ) ;lambda
  ) ;with-extension-registry
) ;let*

(check (arity dispatch-pi-with-config) => '(5 . 5))

(check-report)
