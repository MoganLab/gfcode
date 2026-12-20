;; bind-extension-runtime
;; 为单个会话绑定扩展能力。
;;
;; 语法
;; ----
;; (bind-extension-runtime cfg file [add-dirs])
;;
;; 参数
;; ----
;; cfg : 请求配置，可注入 registry、active-leaf、extension-ui 和 trigger-extension-turn。
;; file : 会话路径或 #f（不落盘）。
;; add-dirs : 额外工作区目录列表（缺省 '()），写入 ctx extra 的 add-dirs。
;;
;; 返回值
;; ----
;; 新配置中的 extension-context 供监听器与命令共享；同一配置、文件和 add-dirs
;; 再次绑定不重置状态，add-dirs 变化时重新绑定。
;; 非法工具名返回 #f 且不改集合；无 UI 或取消返回 #f，空文本保留。非法叶追加抛错。
(import (scheme base)
  (liii check)
  (liii pi ai config runtime)
  (liii pi ai message)
  (liii pi code core extensions)
  (liii pi code core extensions runtime)
) ;import
(check-set-mode! 'report-failed)

(define (op cfg name)
  (cdr (assq name (extension-context-extra (pi-cfg-ref cfg 'extension-context))))
) ;define
(let* ((base '((tools "read" "extra")))
       (count 0)
       (cfg
         (bind-extension-runtime
           (pi-cfg-set base
             'trigger-extension-turn
             (lambda () (set! count (+ count 1)) #t)
           ) ;pi-cfg-set
           #f
         ) ;bind-extension-runtime
       ) ;cfg
       (set-tools (op cfg 'set-active-tools!))
       (get (op cfg 'get-active-tools))
       (saved (get))
       (send (op cfg 'send-message!))
      ) ;
  (check (set-tools '("extra" "extra")) => '("extra"))
  (check (set-tools '("bad")) => #f)
  (check (get) => '("extra"))
  (check (set-tools '()) => '())
  (check ((op (bind-extension-runtime base #f) 'get-active-tools)) => saved)
  (check (set-tools saved) => saved)
  (check (eq? cfg (bind-extension-runtime cfg #f)) => #t)
  (check ((op cfg 'append-state!) "flag" "on") => #f)
  (check ((op cfg 'ui) 'select "Choose" '("one")) => #f)
  (send "note" "first" #f 'follow-up #f)
  (check count => 0)
  (send "note" "second" #t 'follow-up #t)
  (check count => 1)
  (check (map pi-user-message-content ((pi-cfg-ref cfg 'take-extension-initial)))
    =>
    '("first" "second")
  ) ;check
  (send "note" "later" #f 'next-turn #t)
  (check count => 1)
  (check ((pi-cfg-ref cfg 'take-extension-follow)) => '())
  (check ((pi-cfg-ref cfg 'take-extension-initial) #f) => '())
  (check (map pi-user-message-content ((pi-cfg-ref cfg 'take-extension-initial)))
    =>
    '("later")
  ) ;check
  (check ((pi-cfg-ref cfg 'take-extension-initial)) => '())
) ;let*
(let* ((items '())
       (update (lambda (key value) (set! items (list key value)) #t))
       (ui
         (list (cons 'select (lambda (label choices) (car choices)))
           (cons 'editor (lambda (label text) text))
           (cons 'status update)
           (cons 'widget update)
         ) ;list
       ) ;ui
       (call
         (op (bind-extension-runtime (list (cons 'extension-ui ui)) #f) 'ui)
       ) ;call
      ) ;
  (check (call 'select "choose" '("one" "two")) => "one")
  (check (call 'editor "edit" "") => "")
  (check (call 'editor "edit" #f) => #f)
  (call 'status 'one "working")
  (check items => '(one "working"))
  (call 'widget 'one #f)
  (check items => '(one #f))
) ;let*

;; add-dirs：写入 ctx extra；同一文件下 add-dirs 变化必须重新绑定，
;; 否则先以缺省 '() 绑定的调用方（TUI worker 预绑定）会让后续重绑静默失效。
(let* ((base '((tools "read")))
       (ctx-add-dirs
         (lambda (cfg)
           (cdr (assq 'add-dirs (extension-context-extra (pi-cfg-ref cfg 'extension-context)))
           ) ;cdr
         ) ;lambda
       ) ;ctx-add-dirs
      ) ;
  ;; 1. add-dirs 透传到 ctx extra
  (let ((cfg (bind-extension-runtime base #f '("../a" "../b"))))
    (check (ctx-add-dirs cfg) => '("../a" "../b"))
    ;; 2. 同一文件 + 同一 add-dirs：幂等，不重新绑定
    (check (eq? cfg (bind-extension-runtime cfg #f '("../a" "../b"))) => #t)
    ;; 3. 同一文件 + 不同 add-dirs：重新绑定，ctx 随之更新
    (let ((rebound (bind-extension-runtime cfg #f '("../c"))))
      (check (eq? cfg rebound) => #f)
      (check (ctx-add-dirs rebound) => '("../c"))
    ) ;let
  ) ;let
  ;; 4. 缺省绑定后再带 add-dirs 重绑：add-dirs 必须生效
  (let ((cfg (bind-extension-runtime (bind-extension-runtime base #f) #f '("../d"))))
    (check (ctx-add-dirs cfg) => '("../d"))
  ) ;let
  ;; 5. 缺省绑定保持 '()
  (check (ctx-add-dirs (bind-extension-runtime base #f)) => '())
) ;let*

(let* ((base '((provider . "stub") (model-id . "A") (api-key . "key")))
       (cfg (bind-extension-runtime base #f))
       (set-chain! (op cfg 'set-request-chain!))
       (apply-chain (pi-cfg-ref cfg 'extension-apply-chain))
      ) ;
  (set-chain! "best")
  (check (pi-cfg-ref (apply-chain base) 'model-id) => "best")
  (check (pi-cfg-ref (apply-chain base) 'api-key) => #f)
  (check (pi-cfg-ref cfg 'model-id) => "A")
  (check (pi-cfg-ref cfg 'api-key) => "key")
  (check
    (eq? ((pi-cfg-ref (bind-extension-runtime base #f) 'extension-apply-chain) base)
      base
    ) ;eq?
    =>
    #t
  ) ;check
  (set-chain! #f)
  (check (eq? (apply-chain base) base) => #t)
) ;let*

(check-report)
