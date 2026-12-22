;; pi-tui-run-worker
;; 运行单次异步 Worker 会话流程并将流式事件投递至通道。
;;
;; 语法
;; ----
;; (pi-tui-run-worker parsed cfg user-text event-chan . opts)
;;
;; 参数
;; ----
;; parsed : list?
;; 命令行参数。
;; cfg : list?
;; 配置列表。
;; user-text : string?
;; 用户输入消息。
;; event-chan : chan?
;; 事件通道。
;; opts : list?
;; 可选参数，首项为复用的会话文件。
;;
;; 返回值
;; ----
;; any
;; 执行流程结果或捕获异常并投递 error 事件。

(import (scheme base)
  (liii check)
  (liii string)
  (liii go)
  (liii path)
  (liii uuid)
  (liii shutil)
  (liii pi ai log)
  (liii pi ai message)
  (liii pi code core extensions)
  (liii pi code core extensions runtime)
  (gfcode app interactive worker)
) ;import

(check-set-mode! 'report-failed)

(define synced-model
  '((provider . "deepseek")
    (model-id . "fixture")
    (models-store ("deepseek" ("models" (("id" . "fixture"))))))
) ;define

;; 1. 缺失凭证时投递包含 /login 的 error 事件并结束当前轮次
(let ((ev-ch (make-chan 4)) (dir (path->string (path-join (path-temp-dir) (uuid4)))))
  (dynamic-wind (lambda () (pi-log-init! dir))
    (lambda ()
      (pi-tui-run-worker '()
        (cons '(api-key . #f) synced-model)
        "private-prompt"
        ev-ch
      ) ;pi-tui-run-worker
      (let ((ev1 (chan-try-recv! ev-ch #f)) (ev2 (chan-try-recv! ev-ch #f)))
        (check (car ev1) => 'error)
        (check-true (string-contains? (cadr ev1) "/login"))
        (check ev2 => '(agent_settled #f))
      ) ;let
      (let* ((file (pi-log-file-path))
             (log (if (path-exists? file) (path-read-text file) ""))
            ) ;
        (check-true (string-contains? log "tui-worker-error stage=turn tag=credential-error")
        ) ;check-true
        (check-true (string-contains? log ".scm:"))
        (check-false (string-contains? log "private-prompt"))
        (check-false (string-contains? log "/login"))
      ) ;let*
    ) ;lambda
    (lambda () (pi-log-reset!) (rmtree dir #t))
  ) ;dynamic-wind
) ;let

;; 一个 job 可以包含扩展触发的续轮；在最终回合之前不得结算 TUI 队列。
(let ((events (make-chan 32))
      (reg (make-extension-registry))
      (calls 0)
      (file (path->string (path-join (path-temp-dir) (uuid4))))
     ) ;
  (define (settlements)
    (let loop
      ((found '()))
      (let ((ev (chan-try-recv! events #f)))
        (cond ((not ev) (reverse found))
              ((eq? (car ev) 'agent_settled) (loop (cons ev found)))
              (else (loop found))
        ) ;cond
      ) ;let
    ) ;let
  ) ;define
  (define (request . args)
    (set! calls (+ calls 1))
    (check (settlements) => '())
    (pi-assistant-message '() :stop-reason (if (= calls 1) "stop" "aborted"))
  ) ;define
  (pi-on! reg
    'agent_end
    (lambda (ev ctx)
      (when (= calls 1)
        ((cdr (assq 'send-user-message! (extension-context-extra ctx)))
         "continue"
         'follow-up
         #t
        ) ;
      ) ;when
    ) ;lambda
  ) ;pi-on!
  (dynamic-wind (lambda () #t)
    (lambda ()
      ;; 空选择不调用请求函数，不影响下一轮有效选择。
      (pi-tui-run-worker '()
        (list '(provider . "deepseek")
          '(api-key . "test")
          '(model-id . "")
          (cons 'request-fn request)
        ) ;list
        "empty"
        events
        file
      ) ;pi-tui-run-worker
      (check calls => 0)
      (let ((ev (chan-try-recv! events #f)))
        (check (car ev) => 'error)
        (check-true (string-contains? (cadr ev) "/login"))
      ) ;let
      (check (settlements) => '((agent_settled #f)))
      (pi-tui-run-worker '((no-skills . #t) (no-auto-compact . #t))
        (append synced-model
          (list '(api-key . "test")
            '(tools)
            (cons 'config-dir (path-temp-dir))
            (cons 'registry reg)
            (cons 'request-fn request)
          ) ;list
        ) ;append
        "start"
        events
        file
      ) ;pi-tui-run-worker
      (check calls => 2)
      (check (settlements) => '((agent_settled #t)))
    ) ;lambda
    (lambda () (when (file-exists? file) (delete-file file)))
  ) ;dynamic-wind
) ;let

;; 3. Provider 直接抛错：发送 review_fix_clear 扩展清理事件，原 error + agent_settled 顺序不变，不伪造 agent_end
(let* ((reg (make-extension-registry))
       (dir (path->string (path-join (path-temp-dir) (uuid4))))
       (events (make-chan 16))
       (ext-events '())
       (sfile (path->string (path-join (path-temp-dir) (uuid4))))
      ) ;
  (pi-on! reg
    'review_fix_clear
    (lambda (payload ctx) (set! ext-events (append ext-events (list 'cleared))) #t)
  ) ;pi-on!
  (pi-on! reg
    'review_fix_clear
    (lambda (payload ctx) (error 'clear-hook-boom "cleanup listener failed"))
  ) ;pi-on!
  (pi-on! reg
    'agent_end
    (lambda (payload ctx)
      (set! ext-events (append ext-events (list 'agent_end)))
      #t
    ) ;lambda
  ) ;pi-on!
  (dynamic-wind (lambda () (pi-log-init! dir))
    (lambda ()
      (let* ((cfg
               (append synced-model
                 (list '(api-key . "test")
                   '(tools)
                   (cons 'config-dir dir)
                   (cons 'registry reg)
                   (cons 'request-fn (lambda args (error 'provider-boom "provider exploded")))
                 ) ;list
               ) ;append
             ) ;cfg
             (bound (bind-extension-runtime cfg sfile))
            ) ;
        (pi-tui-run-worker '() bound "fix prompt" events sfile)
        (let ((e1 (chan-try-recv! events #f))
              (e2 (chan-try-recv! events #f))
              (e3 (chan-try-recv! events #f))
             ) ;
          (check (car e1) => 'error)
          (check-true (string-contains? (cadr e1) "provider-boom"))
          (check e2 => '(agent_settled #f))
          (check e3 => #f)
        ) ;let
        (check ext-events => '(cleared))
      ) ;let*
    ) ;lambda
    (lambda () (pi-log-reset!) (rmtree dir #t))
  ) ;dynamic-wind
) ;let*

;; 4. 正常完成时不发送 review_fix_clear
(let* ((reg (make-extension-registry))
       (dir (path->string (path-join (path-temp-dir) (uuid4))))
       (events (make-chan 16))
       (cleared 0)
       (sfile (path->string (path-join (path-temp-dir) (uuid4))))
      ) ;
  (pi-on! reg
    'review_fix_clear
    (lambda (payload ctx) (set! cleared (+ cleared 1)) #t)
  ) ;pi-on!
  (dynamic-wind (lambda () (pi-log-init! dir))
    (lambda ()
      (pi-tui-run-worker '((no-skills . #t) (no-auto-compact . #t))
        (append synced-model
          (list '(api-key . "test")
            '(tools)
            (cons 'config-dir dir)
            (cons 'registry reg)
            (cons 'request-fn (lambda args (pi-assistant-message '() :stop-reason "stop")))
          ) ;list
        ) ;append
        "ok"
        events
        sfile
      ) ;pi-tui-run-worker
      (check cleared => 0)
    ) ;lambda
    (lambda ()
      (pi-log-reset!)
      (rmtree dir #t)
      (when (file-exists? sfile)
        (delete-file sfile)
      ) ;when
    ) ;lambda
  ) ;dynamic-wind
) ;let*

(check-report)
