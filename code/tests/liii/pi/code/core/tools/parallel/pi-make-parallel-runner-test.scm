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
;; 结果消息保持源顺序；同文件 edit FIFO；blocked 条目不进入执行器。

(import (scheme base)
  (scheme file)
  (scheme time)
  (liii check)
  (liii path)
  (liii uuid)
  (liii pi agent tools)
  (liii pi ai message)
  (liii pi code core tools)
  (liii pi code core tools parallel)
  (liii pi code core tools mutation-queue)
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

(let* ((calls (list (bash-call "p1" "sleep 1; echo one") (bash-call "p2" "sleep 1; echo two"))
       ) ;calls
       (started (current-jiffy))
       (_ (begin (display "parallel: start") (newline)))
       (messages (pi-execute-tool-calls calls #f 20 (make-cfg)))
       (_ (begin (display "parallel: done") (newline)))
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
  (display "edit: start")
  (newline)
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
  (display "edit: done")
  (newline)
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
  (display "blocked: done")
  (newline)
) ;let

(pi-file-mutation-reset!)
(check-report)
