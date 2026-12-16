;; extension-runtime
;; 在真实扩展加载路径验证队列投递与分支写入。
;;
;; 语法
;; ----
;; (run-agent-loop cfg messages prompt ...)
;;
;; 参数
;; ----
;; cfg : 绑定独立注册表、指定活动叶与假执行器的配置。
;;
;; 返回值
;; ----
;; 三次请求可见原集合、子集和恢复后的集合；分支连续追加且不执行禁用工具。
(import (scheme base)
  (liii check)
  (liii list)
  (liii path)
  (liii uuid)
  (liii string)
  (liii pi ai message)
  (liii pi ai config runtime)
  (liii pi agent tools)
  (liii pi agent loop)
  (liii pi code core extensions)
  (liii pi code modes flow)
  (liii pi code core compaction session)
  (liii pi code core extensions runtime)
) ;import
(check-set-mode! 'report-failed)
(let* ((reg (make-extension-registry))
       (file (path->string (path-join (path-temp-dir) (uuid4))))
       (tools '("read" "probe"))
       (calls 0)
       (requests '())
       (base
         (list (cons 'registry reg)
           (cons 'tools tools)
           '(active-leaf . "a")
           (cons 'execute-tool-call (lambda args (set! calls (+ calls 1))))
         ) ;list
       ) ;base
      ) ;
  (dynamic-wind (lambda ()
                  (path-write-text file
                    "{\"type\":\"session\",\"id\":\"s\"}\n{\"type\":\"custom\",\"id\":\"a\",\"parentId\":null}\n{\"type\":\"custom\",\"id\":\"sibling\",\"parentId\":null}\n"
                  ) ;path-write-text
                ) ;lambda
    (lambda ()
      (check (cdr (assq 'status (pi-load-extension "tests/fixtures/gfcode/runtime-probe.scm" reg))
             ) ;cdr
        =>
        'ok
      ) ;check
      (let* ((cfg (bind-extension-runtime base file))
             (ctx (pi-cfg-ref cfg 'extension-context))
             (extra (extension-context-extra ctx))
            ) ;
        (define (request p c msgs sp names on-event timeout)
          (set! requests (cons names requests))
          (when (= 2 (length requests))
            (let ((result (pi-execute-one-tool-call '((id . "t")
                                                      (name . "probe")
                                                      (arguments)) #f 5 cfg)
                  ) ;result
                 ) ;
              (check (pi-tool-result-message-is-error result) => #t)
            ) ;let
          ) ;when
          (pi-assistant-message '() :stop-reason "stop")
        ) ;define
        (run-agent-loop cfg (list (pi-user-message "hi")) "" #f 10 4 0 #f request)
        (check calls => 0)
        (check (reverse requests) => (list tools '("read") tools))
        (let ((entries ((cdr (assq 'branch-entries extra)))))
          (check
            (map (lambda (e) (cdr (assoc "type" e))) entries)
            =>
            '("custom" "custom" "custom_message" "custom_message")
          ) ;check
          (check (cdr (assoc "parentId" (cadr entries))) => "a")
          (check (cdr (assoc "parentId" (caddr entries)))
            =>
            (cdr (assoc "id" (cadr entries)))
          ) ;check
        ) ;let
      ) ;let*
    ) ;lambda
    (lambda () (delete-file file))
  ) ;dynamic-wind
) ;let*
(let ((file (path->string (path-join (path-temp-dir) (uuid4))))
      (requests '())
      (starts 0)
     ) ;
  (define (request p cfg msgs sp tools on-event timeout)
    (set! requests
      (cons (map pi-user-message-content (filter pi-user-message? msgs)) requests)
    ) ;set!
    (pi-assistant-message '() :stop-reason "stop")
  ) ;define
  (dynamic-wind (lambda () (path-write-text file "{\"type\":\"session\",\"id\":\"s\"}\n"))
    (lambda ()
      (let* ((cfg
               (bind-extension-runtime
                 (list '(tools)
                   (cons 'config-dir (path-temp-dir))
                   (cons 'registry (make-extension-registry))
                   (cons 'request-fn request)
                   (cons 'trigger-extension-turn (lambda () (set! starts (+ starts 1)) #t))
                 ) ;list
                 file
               ) ;bind-extension-runtime
             ) ;cfg
             (ctx (pi-cfg-ref cfg 'extension-context))
             (send (cdr (assq 'send-message! (extension-context-extra ctx))))
             (parsed '((no-skills . #t) (no-auto-compact . #t)))
            ) ;
        (send "note" "first" #f 'follow-up #f)
        (send "note" "later" #f 'next-turn #t)
        (check starts => 0)
        (send "note" "go" #f 'follow-up #t)
        (check starts => 1)
        (run-session-flow parsed cfg "" #f (lambda (msgs) #t) file)
        (check requests => '(("first" "go")))
        (run-session-flow parsed cfg "user" #f (lambda (msgs) #t) file)
        (check (car requests) => '("first" "go" "later" "user"))
        (check (length requests) => 2)
        (check
          (map (lambda (e) (cdr (assoc "type" e))) (pi-read-session-entries file))
          =>
          '("session" "custom_message" "custom_message" "custom_message"
            "message" "message" "message")
        ) ;check
      ) ;let*
    ) ;lambda
    (lambda () (delete-file file))
  ) ;dynamic-wind
) ;let

(let ((seen '()))
  (define (request p c msgs sp tools emit timeout)
    (set! seen (cons tools seen))
    (check (string-contains? sp "- grep: ") => (if (member "grep" tools) #t #f))
    (check (string-contains? sp "- bash: ") => (if (member "bash" tools) #t #f))
    (pi-assistant-message '() :stop-reason "stop")
  ) ;define
  (let* ((cfg
           (bind-extension-runtime (list '(tools "read" "bash")
                                     '(discovery-tools "grep")
                                     (cons 'config-dir (path-temp-dir))
                                     (cons 'registry (make-extension-registry))
                                     (cons 'request-fn request)
                                   ) ;list
             #f
           ) ;bind-extension-runtime
         ) ;cfg
         (extra (extension-context-extra (pi-cfg-ref cfg 'extension-context)))
        ) ;
    (define (run)
      (run-session-flow '((no-session . #t)
                          (no-skills . #t)
                          (no-auto-compact . #t))
        cfg
        "hello"
        #f
        (lambda args #t)
        #f
      ) ;run-session-flow
    ) ;define
    ((cdr (assq 'activate-discovery-tools! extra)) '("read"))
    (run)
    ((cdr (assq 'set-active-tools! extra)) '("read" "bash"))
    (run)
    (check seen => '(("read" "bash") ("read" "grep")))
  ) ;let*
) ;let

(check-report)
