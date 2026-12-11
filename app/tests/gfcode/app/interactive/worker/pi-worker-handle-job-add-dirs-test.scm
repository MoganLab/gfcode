;; pi-worker-handle-job
;; TUI worker 预绑定扩展运行时必须带上 parsed 的 add-dirs：guard 等扩展从
;; ctx extra 读取额外工作区，漏传会让整个 TUI 会话退化为“只有主工作区”。
;;
;; 语法
;; ----
;; (pi-worker-handle-job job parsed cfg sfile-box event-chan abort-chan)
;;
;; 参数
;; ----
;; job : pair?
;; (extension_command name args) 形式的任务，走 runtime-job? 预绑定分支。
;; parsed : alist?
;; worker CLI 参数，含 -w/--add-dir 解析出的 add-dirs。
;; cfg : alist?
;; worker 运行配置。
;; sfile-box : vector?
;; 会话文件盒。
;; event-chan : chan?
;; TUI 事件通道。
;; abort-chan : chan?
;; ESC 中止信号通道。
;;
;; 返回值
;; ----
;; alist?
;; 本 job 结算后的 effective-cfg，其 extension-context 的 extra 携带 add-dirs。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii go)
  (liii path)
  (liii shutil)
  (liii pi code cli args)
  (liii pi code core extensions)
  (liii pi code core extension-result)
  (gfcode app interactive worker)
) ;import

(check-set-mode! 'report-failed)

(define TMP-AGENT-DIR
  (path->string (path-join (path-temp-dir) "pi-worker-add-dirs-test"))
) ;define

(when (file-exists? TMP-AGENT-DIR)
  (rmtree TMP-AGENT-DIR #t)
) ;when

(let* ((registry (make-extension-registry))
       (ev-chan (make-chan 16))
       (abort-chan (make-chan 4))
       (command (make-extension-command-def "/add-dirs-probe"
                  "probe"
                  (lambda (args ctx) (make-review-no-files "nothing" #f))
                ) ;make-extension-command-def
       ) ;command
      ) ;
  (register-command! registry command)
  (set-default-extension-registry! registry)
  (let* ((parsed (parse-pi-args '("-w" "../lib" "--add-dir" "../vendor")))
         (cfg (list (cons 'config-dir TMP-AGENT-DIR) (cons 'agent-dir TMP-AGENT-DIR)))
         (new-cfg (pi-worker-handle-job (list 'extension_command "/add-dirs-probe" "")
                    parsed
                    cfg
                    (vector #f)
                    ev-chan
                    abort-chan
                  ) ;pi-worker-handle-job
         ) ;new-cfg
         (ctx (cdr (assoc 'extension-context new-cfg)))
        ) ;
    ;; 1. 预绑定确实发生：返回配置携带 extension-context
    (check-true (extension-context? ctx))
    ;; 2. ctx extra 里的 add-dirs 与 parsed 一致（TUI 额外工作区生效）
    (check (cdr (assq 'add-dirs (extension-context-extra ctx)))
      =>
      '("../lib" "../vendor")
    ) ;check
  ) ;let*
  (set-default-extension-registry! #f)
  (when (file-exists? TMP-AGENT-DIR)
    (rmtree TMP-AGENT-DIR #t)
  ) ;when
) ;let*

(check-report)
