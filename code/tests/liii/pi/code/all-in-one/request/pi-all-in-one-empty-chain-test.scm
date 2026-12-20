;; pi-all-in-one-request-stream 空链提前返回
;; 空链（节点列表为空）命中时请求门面不进入调度器与 recovery，立即返回带
;; /config 提示的配置错误。
;;
;; 语法
;; ----
;; (pi-all-in-one-request-stream provider config messages system-prompt
;;   tools on-event timeout [probe-fn request-fn])
;;
;; 参数
;; ----
;; provider : string
;; 元供应商标识 all-in-one。
;; config : <pi-config>
;; 主会话配置（本测试用 alist 形态的隔离夹具构造，含 config-dir、model-id）。
;; messages : list
;; 主会话消息。
;; system-prompt : string
;; 主会话系统提示词。
;; tools、on-event、timeout : any
;; 原样传给真实请求函数。
;; probe-fn、request-fn : procedure (可选)
;; 测试用预检与真实请求函数。
;;
;; 返回值
;; ----
;; <pi-assistant-message>
;; 空链立即返回 stop-reason=error 的配置错误，文案包含链 ID 与 /config 提示。
;;
;; 说明
;; ----
;; 空链是配置缺失而非临时故障，等待与重试无法解决。默认链 best/fast 默认
;; 节点列表为空，自定义链也可能为空。门面在解析链之后、进入调度器之前判定
;; 节点列表为空即提前返回，不探活、不真实请求；即使 continuous=true 也不进入
;; recovery 等待与重试。非空链的全链枯竭仍按既有规则接入 recovery，回归见
;; pi-all-in-one-request-stream-test.scm。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii os)
  (liii path)
  (liii shutil)
  (liii string)
  (liii pi ai message)
  (liii pi code all-in-one request)
  (liii pi code all-in-one state)
) ;import

(check-set-mode! 'report-failed)

(define EMPTY-DIR
  (path->string
    (path-join (path-temp-dir)
      (string-append "aio-empty-chain-test-" (number->string (getpid)))
    ) ;path-join
  ) ;path->string
) ;define

(when (file-exists? EMPTY-DIR)
  (rmtree EMPTY-DIR #t)
) ;when
(path-mkdir (path EMPTY-DIR) :parents #t :exist-ok #t)

;; 此夹具不写 all-in-one.json，让 all-in-one-load-or-default-config 回退到
;; 默认配置（continuous=true、max-wait-ms=3600000），从而确认即使开启连续等待，
;; 空链也不会触发等待与重试。

;; 默认空链 best：连续等待开启也不等待、不探活、不真实请求
(pi-chain-reset-state!)
(let ((probed '()) (requested '()) (slept '()))
  (let ((response
          (pi-all-in-one-request-stream "all-in-one"
            (list (cons 'provider "all-in-one")
              (cons 'model-id "best")
              (cons 'config-dir EMPTY-DIR)
              (cons 'sleep-fn (lambda (ms) (set! slept (cons ms slept))))
            ) ;list
            (list (pi-user-message "work"))
            "system"
            '()
            #f
            60
            (lambda (node . args) (set! probed (cons (chain-node-model node) probed)) #f)
            (lambda (provider config . args)
              (set! requested (cons (cdr (assoc 'model-id config)) requested))
              (pi-assistant-message '() "stop")
            ) ;lambda
          ) ;pi-all-in-one-request-stream
        ) ;response
       ) ;
    (check (pi-assistant-message-stop-reason response) => "error")
    (check-true (string-contains? (pi-assistant-message-error-message response)
                  "all-in-one/best 未配置任何节点"
                ) ;string-contains?
    ) ;check-true
    (check-true (string-contains? (pi-assistant-message-error-message response) "/config")
    ) ;check-true
    (check probed => '())
    (check requested => '())
    (check slept => '())
  ) ;let
) ;let

;; 默认空链 fast：同样的提前返回文案包含链 ID
(pi-chain-reset-state!)
(let ((probed '()) (requested '()))
  (let ((response
          (pi-all-in-one-request-stream "all-in-one"
            (list (cons 'provider "all-in-one")
              (cons 'model-id "fast")
              (cons 'config-dir EMPTY-DIR)
            ) ;list
            (list (pi-user-message "work"))
            "system"
            '()
            #f
            60
            (lambda (node . args) (set! probed (cons (chain-node-model node) probed)) #f)
            (lambda (provider config . args)
              (set! requested (cons (cdr (assoc 'model-id config)) requested))
              (pi-assistant-message '() "stop")
            ) ;lambda
          ) ;pi-all-in-one-request-stream
        ) ;response
       ) ;
    (check (pi-assistant-message-stop-reason response) => "error")
    (check-true (string-contains? (pi-assistant-message-error-message response)
                  "all-in-one/fast 未配置任何节点"
                ) ;string-contains?
    ) ;check-true
    (check probed => '())
    (check requested => '())
  ) ;let
) ;let

;; 自定义空链：用户配置了一条节点列表为空的链，同样立即返回配置错误
(path-write-text (path->string (path-join EMPTY-DIR "all-in-one.json"))
  "{\"provider\":\"all-in-one\",\"continuous\":true,\"chains\":[{\"id\":\"custom-empty\",\"nodes\":[]}]}"
) ;path-write-text
(pi-chain-reset-state!)
(let ((probed '()) (requested '()))
  (let ((response
          (pi-all-in-one-request-stream "all-in-one"
            (list (cons 'provider "all-in-one")
              (cons 'model-id "custom-empty")
              (cons 'config-dir EMPTY-DIR)
            ) ;list
            (list (pi-user-message "work"))
            "system"
            '()
            #f
            60
            (lambda (node . args) (set! probed (cons (chain-node-model node) probed)) #f)
            (lambda (provider config . args)
              (set! requested (cons (cdr (assoc 'model-id config)) requested))
              (pi-assistant-message '() "stop")
            ) ;lambda
          ) ;pi-all-in-one-request-stream
        ) ;response
       ) ;
    (check (pi-assistant-message-stop-reason response) => "error")
    (check-true (string-contains? (pi-assistant-message-error-message response)
                  "all-in-one/custom-empty 未配置任何节点"
                ) ;string-contains?
    ) ;check-true
    (check probed => '())
    (check requested => '())
  ) ;let
) ;let

(when (file-exists? EMPTY-DIR)
  (rmtree EMPTY-DIR #t)
) ;when

(check-report)
