;; pi-worker-handle-job 的 session_file 事件回投
;; 首次执行对话任务（else 分支）惰性创建会话文件后，经 event-chan 回投
;; session_file 事件，供 app 记录为退出统计依据（--continue/新建会话场景）。
;;
;; 语法
;; ----
;; （本测试文件不导出函数，仅驱动 pi-worker-handle-job 并断言 session_file 事件）
;;
;; 参数
;; ----
;; 无
;;
;; 返回值
;; ------
;; unspecified
;; 无返回值。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii string)
  (liii path)
  (liii shutil)
  (liii go)
  (liii pi ai message)
  (liii pi code cli args)
  (liii pi code config)
  (liii pi code core extensions)
  (liii pi code core session-manager)
  (gfcode app interactive worker)
) ;import

(check-set-mode! 'report-failed)

(define TMP-AGENT-DIR
  (path->string (path-join (path-temp-dir) "pi-worker-session-file-event-test"))
) ;define

(when (file-exists? TMP-AGENT-DIR)
  (rmtree TMP-AGENT-DIR #t)
) ;when

;; 首次对话任务惰性创建会话文件并回投 session_file（在 run-session-flow 之前
;; 投递，故即使后续流程报错，该事件也已到达）
(let* ((env (list (cons "PI_CODING_AGENT_DIR" TMP-AGENT-DIR)))
       (parsed (parse-pi-args '()))
       (cfg (resolve-pi-config parsed env))
       (cfg
         (list (cons 'provider "deepseek")
           (cons 'api-key "test")
           (cons 'tools '())
           (cons 'config-dir (path->string (path-temp-dir)))
           (cons 'registry (default-extension-registry))
           (cons 'settings (pi-cfg-ref cfg 'settings))
           (cons 'agent-dir (pi-cfg-ref cfg 'agent-dir))
         ) ;list
       ) ;cfg
       (box (vector #f))
       (ev-chan (make-chan 16))
      ) ;
  (pi-worker-handle-job (list "hello" #f "deepseek" #f #f)
    parsed
    cfg
    box
    ev-chan
    #f
  ) ;pi-worker-handle-job
  ;; 首个事件为 session_file，载荷为刚创建的会话文件路径
  (let ((pin-ev (chan-try-recv! ev-chan #f)))
    (check-true (pair? pin-ev))
    (check (car pin-ev) => 'session_file)
    (check-true (string? (cadr pin-ev)))
    (check (cadr pin-ev) => (vector-ref box 0))
  ) ;let
  (when (file-exists? TMP-AGENT-DIR)
    (rmtree TMP-AGENT-DIR #t)
  ) ;when
) ;let*

(check-report)
