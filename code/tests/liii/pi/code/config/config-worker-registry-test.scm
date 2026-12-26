;; extension-registry-default-tool-names
;; 返回扩展注册表中声明 default-active? 的工具名列表，并验证 worker 会话中的可用性。
;;
;; 语法
;; ----
;; (extension-registry-default-tool-names registry)
;;
;; 参数
;; ----
;; registry : extension-registry
;; 扩展注册表对象。
;;
;; 返回值
;; ----
;; list
;; 默认激活的扩展工具名列表。

(set! *load-path*
  (append (list "../review" "../web-search" "review" "web-search" "../.gf" ".gf")
    *load-path*
  ) ;append
) ;set!

(import (liii check)
  (liii os)
  (liii go)
  (liii pi code cli args)
  (liii pi code config)
  (liii pi code core extensions)
) ;import

(check-set-mode! 'report-failed)

(define CONFIG_EMPTY_DIR
  (cond ((file-exists? "code/tests/fixtures/config-empty")
         "code/tests/fixtures/config-empty"
        ) ;
        ((file-exists? "tests/fixtures/config-empty") "tests/fixtures/config-empty")
        (else "../code/tests/fixtures/config-empty")
  ) ;cond
) ;define

;; 默认注册表含声明 default-active? 的 web_search
(let ((reg (or (current-extension-registry) (default-extension-registry))))
  (check (extension-registry-default-tool-names reg) => '("web_search"))
) ;let

;; TUI worker 独立 s7 会话中扩展注册表可用
(let* ((ch (make-chan 1)))
  (spawn-task (lambda () (extension-registry-default-tool-names (default-extension-registry)))
    '()
    ch
  ) ;spawn-task
  (let ((res (chan-recv! ch 10000)))
    (check (task-result-ok? res) => #t)
    (check (member "web_search" (task-result-value res)) => '("web_search"))
  ) ;let
) ;let*

;; worker 会话中 parse-pi-args + resolve-pi-config 保留扩展默认工具
(let* ((_ (putenv "PI_CODING_AGENT_DIR" CONFIG_EMPTY_DIR)) (ch (make-chan 1)))
  (spawn-task
    (lambda ()
      (let* ((parsed (parse-pi-args '()))
             (cfg (resolve-pi-config parsed (get-environment-variables)))
            ) ;
        (pi-cfg-ref cfg 'tools)
      ) ;let*
    ) ;lambda
    '()
    ch
  ) ;spawn-task
  (let ((res (chan-recv! ch 30000)))
    (check (task-result-ok? res) => #t)
    (check (member "web_search" (task-result-value res)) => '("web_search"))
  ) ;let
  (unsetenv "PI_CODING_AGENT_DIR")
) ;let*

(check-report)
