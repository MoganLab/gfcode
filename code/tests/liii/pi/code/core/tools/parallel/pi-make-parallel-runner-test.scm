;; pi-make-parallel-runner
;; 构造真实并行工具执行器并接入 agent 批次分发。
;;
;; 语法
;; ----
;; (pi-make-parallel-runner opt-config)
;;
;; 参数
;; ----
;; opt-config : list? 或 pi-config?，含 execute-tool-call/gfsh。
;;
;; 返回值
;; ----
;; procedure?，可由 config 的 parallel-runner 注入。两条 sleep 并发执行，
;; 结果消息保持源顺序；同文件 edit FIFO；blocked 条目不进入执行器；
;; inline 工具的落盘路径使用批次 cwd 快照，中途进程 cwd 变化不错位。

(import (scheme base)
  (scheme file)
  (scheme time)
  (liii check)
  (liii either)
  (liii os)
  (liii path)
  (liii subprocess)
  (liii time)
  (liii uuid)
  (liii pi agent tools)
  (liii pi ai message)
  (liii pi ai tools result)
  (liii pi code core tools)
  (liii pi code core tools parallel)
) ;import

(check-set-mode! 'report-failed)

(define (make-cfg)
  (let ((cfg (list (cons 'execute-tool-call execute-tool-call)
               (cons 'tool-resolver get-tool-definition)
             ) ;list
        ) ;cfg
       ) ;
    (cons (cons 'parallel-runner (pi-make-parallel-runner cfg)) cfg)
  ) ;let
) ;define

(define (bash-call id command)
  `((id . ,id) (name . "bash") (arguments ("command" . ,command)))
) ;define

(define (write-call id path content)
  `((id . ,id)
    (name . "write")
    (arguments ("path" . ,path) ("content" . ,content)))
) ;define

(let* ((calls (list (bash-call "p1" "sleep 1; echo one") (bash-call "p2" "sleep 1; echo two"))
       ) ;calls
       (started (current-jiffy))
       (messages (pi-execute-tool-calls calls #f 20 (make-cfg)))
       (elapsed (/ (- (current-jiffy) started) (jiffies-per-second)))
      ) ;
  (check (map pi-tool-result-message-tool-call-id messages) => '("p1" "p2"))
  (check (map pi-tool-result-message-is-error messages) => '(#f #f))
  (check (< elapsed 2) => #t)
) ;let*

(let* ((path
         (path->string (path-join (path-temp-dir) (string-append (uuid4) ".txt")))
       ) ;path
       (edit-call
         (lambda (id old new)
           `((id . ,id)
             (name . "edit")
             (arguments ("path" . ,path)
               ("edits" . #((("oldText" . ,old) ("newText" . ,new))))))
         ) ;lambda
       ) ;edit-call
      ) ;
  (path-write-text path "AAA BBB")
  (let ((messages (pi-execute-tool-calls (list (edit-call "e1" "AAA" "XXX") (edit-call "e2" "BBB" "YYY"))
                    #f
                    20
                    (make-cfg)
                  ) ;pi-execute-tool-calls
        ) ;messages
       ) ;
    (check (map pi-tool-result-message-is-error messages) => '(#f #f))
    (check (path-read-text path) => "XXX YYY")
  ) ;let
  (delete-file path)
) ;let*

;; settle/扩展事件异常时，dynamic-wind 必须回收已启动 bash。
(let* ((pid-file (path->string (path-join (path-temp-dir) (uuid4))))
       (command (string-append "python3 -c \"import os,time,pathlib; pathlib.Path(r'"
                  pid-file
                  "').write_text(str(os.getpid())); time.sleep(30)\""
                ) ;string-append
       ) ;command
       (cfg (make-cfg))
       (runner (cdr (assq 'parallel-runner cfg)))
       (bash-entry
         `((call (id . "cleanup")
             (name . "bash")
             (arguments (("command" . ,command))))
           (state . ready)
           (args ("command" . ,command))
           (settled . #f))
       ) ;bash-entry
       (caught #f)
      ) ;
  (catch #t
    (lambda ()
      (runner (list bash-entry)
        #f
        #f
        (lambda (entry outcome) (error 'test-settle-error "intentional"))
        20
      ) ;runner
    ) ;lambda
    (lambda (tag . info) (set! caught tag))
  ) ;catch
  (check caught => 'test-settle-error)
  ;; 进程派生与首轮调度之间允许一小段启动延迟。
  (let wait-ready
    ((remaining 100))
    (when (and (not (file-exists? pid-file)) (> remaining 0))
      (sleep 0.01)
      (wait-ready (- remaining 1))
    ) ;when
  ) ;let
  (let ((pid (call-with-input-file pid-file (lambda (port) (read port)))))
    (check-true (number? pid))
    (when (number? pid)
      (unless (os-windows?)
        (check-true
          (either-left? (run-either (list "/bin/kill" "-0" (number->string pid)) :stderr 'capture)
          ) ;either-left?
        ) ;check-true
      ) ;unless
    ) ;when
  ) ;let
  (delete-file pid-file)
) ;let*

(let ((hooked
        (cons
          (cons 'emit-extension-event
            (lambda (kind payload)
              (if (eq? kind 'tool_call)
                '((action . block) (reason . "blocked"))
                '((action . continue))
              ) ;if
            ) ;lambda
          ) ;cons
          (make-cfg)
        ) ;cons
      ) ;hooked
     ) ;
  (let ((messages (pi-execute-tool-calls (list (bash-call "b1" "echo must-not-run")) #f 20 hooked)
        ) ;messages
       ) ;
    (check (pi-tool-result-message-is-error (car messages)) => #t)
    (check
      (pi-text-block-text (car (pi-tool-result-message-content (car messages))))
      =>
      "blocked"
    ) ;check
  ) ;let
) ;let

;; cwd 快照闭环：首个 inline 工具执行中切换进程 cwd（模拟扩展 cd），
;; 后续 write 的相对路径仍按批次开始时的快照落盘，不错位。
(let* ((base-dir
         (path->string (path-join (path-temp-dir) (string-append "cwd-" (uuid4))))
       ) ;base-dir
       (other-dir
         (path->string (path-join (path-temp-dir) (string-append "cwd-" (uuid4))))
       ) ;other-dir
       (orig-cwd (getcwd))
       (chdir-call `((id . "cd") (name . "chdir-tool") (arguments)))
       (cfg
         (list
           (cons 'execute-tool-call
             (lambda (name args . opts)
               (if (equal? name "chdir-tool")
                 (begin
                   (chdir other-dir)
                   (pi-tool-result "moved" #f)
                 ) ;begin
                 (apply execute-tool-call name args opts)
               ) ;if
             ) ;lambda
           ) ;cons
           (cons 'tool-resolver get-tool-definition)
         ) ;list
       ) ;cfg
       (runner-cfg (cons (cons 'parallel-runner (pi-make-parallel-runner cfg)) cfg))
      ) ;
  (path-mkdir (path base-dir) :parents #t :exist-ok #t)
  (path-mkdir (path other-dir) :parents #t :exist-ok #t)
  (chdir base-dir)
  (dynamic-wind (lambda () #f)
    (lambda ()
      (let ((messages (pi-execute-tool-calls (list chdir-call (write-call "w1" "out.txt" "snapshot"))
                        #f
                        20
                        runner-cfg
                      ) ;pi-execute-tool-calls
            ) ;messages
           ) ;
        (check (map pi-tool-result-message-is-error messages) => '(#f #f))
        ;; 落盘在快照目录，而非执行中途切换后的新 cwd
        (check (path-exists? (path-join (path base-dir) "out.txt")) => #t)
        (check (path-exists? (path-join (path other-dir) "out.txt")) => #f)
        (check (path-read-text (path-join (path base-dir) "out.txt")) => "snapshot")
      ) ;let
    ) ;lambda
    (lambda ()
      (chdir orig-cwd)
      (let ((out (path-join (path base-dir) "out.txt")))
        (when (path-exists? out)
          (delete-file (path->string out))
        ) ;when
      ) ;let
      (path-rmdir (path base-dir))
      (path-rmdir (path other-dir))
    ) ;lambda
  ) ;dynamic-wind
) ;let*

(check-report)
