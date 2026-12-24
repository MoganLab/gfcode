;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; 退出时清理本会话后台任务（对齐上游 pi 的 killTrackedDetachedChildren）。
;;
;; 语义：gfsh 的 `&` 后台以 :detached #t 派生，已通过 CREATE_BREAKAWAY_FROM_JOB
;; 逃出宿主 Job，会话内可跨多次 bash 工具调用存活；为避免退出后孤儿累积，
;; 退出时读取本对话 jobs.json（GF_SESSION_JOBS_FILE 注入，每对话唯一）登记的
;; pid，通过 process-kill-tree 回收。有登记项时先显示
;; “Killing background jobs:” header 并 flush（让用户立即看到清理开始），
;; 再逐项处理：合法 pid 打印 `check <pid>`；紧接着打印
;; `kill <pid>: <命令名>` 并 flush 后 kill（kill 行带可读命令名：登记的
;; bash 文本，旧版登记降级 argv，便于排查）；process-kill-tree 成功返回 #t
;; 则打印 `done <pid>`。无登记项时静默。
;;
;; 这里只有 jobs.json 中的 PID，没有 process-alive? 所需的进程对象，因此不
;; 通过 tasklist、ps 或 kill -0 等外部命令另做存活探测。process-kill-tree
;; 直接接受正整数 PID，对已退出或不存在的 PID 幂等返回 #t，由库统一处理
;; 跨平台进程回收。
(define-library (gfcode app interactive bg-cleanup)
  (export pi-app-cleanup-bg-jobs!)
  (import (scheme base)
    (scheme file)
    (liii os)
    (liii path)
    (liii string)
    (liii list)
    (liii json)
    (liii subprocess)
    (liii tui)
  ) ;import
  (begin

    (define (%bg-jobs-file)
      (let ((sfile (getenv "GF_SESSION_JOBS_FILE")) (sdir (getenv "GF_SESSION_DIR")))
        (cond
         ((and sfile (not (string-null? sfile))) sfile)
         ((and sdir (not (string-null? sdir)))
          (path->string (path-join sdir "jobs.json"))
         ) ;
         (else #f)
        ) ;cond
      ) ;let
    ) ;define

    (define (%safe-pid? pid)
      (and (integer? pid) (exact? pid) (> pid 0))
    ) ;define

    (define (%read-jobs file)
      (guard (e (#t #()))
        (let ((data (call-with-input-file file (lambda (p) (read-json p)))))
          (if (vector? data) data #())
        ) ;let
      ) ;guard
    ) ;define

    (define (%truncate-display s)
      (if (> (string-length s) 80) (string-append (substring s 0 77) "...") s)
    ) ;define

    (define (%argv->string argv)
      (%truncate-display
        (string-join
          (map (lambda (x) (if (string? x) x (object->string x))) (vector->list argv))
          " "
        ) ;string-join
      ) ;%truncate-display
    ) ;define

    (define (%entry-ok? entry)
      (and (vector? entry) (>= (vector-length entry) 3))
    ) ;define

    (define (%entry-display entry)
      (cond
       ((and (>= (vector-length entry) 5) (string? (vector-ref entry 4)))
        (%truncate-display (vector-ref entry 4))
       ) ;
       ((vector? (vector-ref entry 2)) (%argv->string (vector-ref entry 2)))
       (else "<argv unavailable>")
      ) ;cond
    ) ;define

    (define (%kill-jobs! term jobs)
      (let ((show? (standard-terminal? term)))
        (when (and show? (pair? jobs))
          (terminal-write term "\r\nKilling background jobs:\r\n")
          (terminal-flush term)
        ) ;when
        (for-each (lambda (entry) (%kill-entry! term show? entry)) jobs)
      ) ;let
    ) ;define

    (define (%kill-entry! term show? entry)
      (when (%entry-ok? entry)
        (catch #t (lambda () (%kill-one! term show? entry)) (lambda args #f))
      ) ;when
    ) ;define

    (define (%kill-one! term show? entry)
      (let ((pid (vector-ref entry 0)))
        (when (%safe-pid? pid)
          (when show?
            (terminal-write term (string-append "  check " (number->string pid) "\r\n"))
            (terminal-flush term)
            (terminal-write term
              (string-append "  kill  "
                (number->string pid)
                ": "
                (%entry-display entry)
                "\r\n"
              ) ;string-append
            ) ;terminal-write
            (terminal-flush term)
          ) ;when
          (let ((ok (catch #t (lambda () (process-kill-tree pid)) (lambda args #f))))
            (when (and show? ok)
              (terminal-write term (string-append "  done  " (number->string pid) "\r\n"))
              (terminal-flush term)
            ) ;when
          ) ;let
        ) ;when
      ) ;let
    ) ;define

    (define (pi-app-cleanup-bg-jobs! term)
      (catch #t
        (lambda ()
          (let ((file (%bg-jobs-file)))
            (when (and file (file-exists? file))
              (%kill-jobs! term (vector->list (%read-jobs file)))
            ) ;when
          ) ;let
        ) ;lambda
        (lambda args #f)
      ) ;catch
    ) ;define

  ) ;begin
) ;define-library
