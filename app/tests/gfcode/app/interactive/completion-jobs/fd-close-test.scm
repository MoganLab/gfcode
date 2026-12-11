;; make-completion-jobs
;; 验证关闭后台补全后真实 fd 已被回收，而非仅将 UI 清空。
;; 语法
;; ----
;; (jobs 'close)
;; 参数
;; ----
;; jobs 持有一个在临时仓库中执行的搜索。
;; 返回值
;; ----
;; 关闭后原进程号不存在。测试需要 POSIX FIFO 和 fd/fdfind。
(import (scheme base)
  (liii check)
  (liii path)
  (liii os)
  (liii shutil)
  (liii tempfile)
  (liii time)
  (only (liii subprocess) run)
  (gfcode app interactive completion-jobs)
) ;import
(check-set-mode! 'report-failed)
(let ((tool (or (which "fd") (which "fdfind"))))
  (when (and tool (not (os-windows?)))
    (with-temp-dir
      (lambda (root)
        (let* ((old (getenv "PATH"))
               (pid-file (path-join root "pid"))
               (jobs (make-completion-jobs))
              ) ;
          ;; exec 保留 PID；fd 读 .ignore 时阻塞在 FIFO，消除进程提前自然退出的竞态。
          (path-write-text (path-join root "fd")
            (string-append "#!/bin/sh\necho $$ > pid\nexec \"" tool "\" \"$@\"\n")
          ) ;path-write-text
          (check (run '("sh" "-c" "chmod +x fd && mkfifo .ignore") :cwd root) => 0)
          (dynamic-wind
            (lambda () (putenv "PATH" (string-append (path->string root) ":" old)))
            (lambda ()
              (jobs 'request
                `((reason . tab)
                  (cwd . ,(path->string root))
                  (context at-file "@a" "a" #f 0))
              ) ;jobs
              (jobs 'poll)
              (let loop
                ((left 300))
                (unless (or (zero? left) (path-exists? pid-file))
                  (sleep 0.01)
                  (loop (- left 1))
                ) ;unless
              ) ;let
              (check (run '("sh" "-c" "kill -0 $(cat pid)") :cwd root) => 0)
              (jobs 'close)
              (check (run '("sh"
                            "-c"
                            "test -s pid && ! kill -0 $(cat pid) 2>/dev/null") :cwd root)
                =>
                0
              ) ;check
            ) ;lambda
            (lambda () (jobs 'close) (putenv "PATH" old))
          ) ;dynamic-wind
        ) ;let*
      ) ;lambda
    ) ;with-temp-dir
  ) ;when
) ;let

(check-report)
