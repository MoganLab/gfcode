;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; 退出时清理本会话后台任务（对齐上游 pi 的 killTrackedDetachedChildren）。
;;
;; 语义：gfsh 的 `&` 后台以 :detached #t 派生，已通过 CREATE_BREAKAWAY_FROM_JOB
;; 逃出宿主 Job，会话内可跨多次 bash 工具调用存活；为避免退出后孤儿累积，
;; 退出时读取本会话 jobs.json（GF_SESSION_DIR 注入，每会话唯一）登记的
;; pid，对仍存活的进程调 process-kill-tree 回收。逐项处理：确认存活后
;; 立即在终端显示该项的 pid 与可读命令名（登记的 bash 文本，旧版登记
;; 降级 argv）并 flush，紧接着执行 kill，用户实时看到“正在处理这个”。
;; 已自然退出的进程不显示、不报错。
;;
;; 存活探测跨平台：Windows 用 tasklist /FI + 输出含 pid 判定（CSV 行含
;; 进程名与 pid，找不到时输出本地化"无匹配"提示，其内不含 pid 数字）；
;; POSIX 用 kill -0（退出码 0 为存活）。kill -0 失败也可能源于权限而非
;; 进程已死，此时按存活处理（宁可多杀一次 no-op，不漏留孤儿）。
(define-library (gfcode app interactive bg-cleanup)
  (export pi-app-cleanup-bg-jobs!)
  (import (scheme base)
    (scheme file)
    (liii os)
    (liii path)
    (liii string)
    (liii list)
    (liii json)
    (liii either)
    (liii subprocess)
    (liii tui)
  ) ;import
  (begin

    ;; 本会话后台登记表路径：GF_SESSION_DIR 注入优先，无则不清理。
    ;; （gfsh 兜底到 shell 域根目录的 jobs.json 跨会话共享，退出清理
    ;; 只应处理本会话登记的进程，故无 session 上下文时不清理。）
    (define (%bg-jobs-file)
      (let ((sdir (getenv "GF_SESSION_DIR")))
        (and sdir (not (string-null? sdir)) (path->string (path-join sdir "jobs.json")))
      ) ;let
    ) ;define

    ;; 跨平台存活探测：返回 #t 存活、#f 已退出。
    (define (%pid-alive? pid)
      (if (os-windows?)
        (let* ((r
                 (run-either (list "tasklist"
                               "/FI"
                               (string-append "PID eq " (number->string pid))
                               "/NH"
                               "/FO"
                               "CSV"
                             ) ;list
                   :stdout  'capture
                   :stderr  'discard
                   :timeout 5
                 ) ;run-either
               ) ;r
               (out (if (either-right? r) (to-right r) ""))
              ) ;
          (string-contains out (number->string pid))
        ) ;let*
        ;; POSIX: kill -0 退出码 0 为存活；非 0 可能是权限不足（按存活处理）
        (let ((code
                (run (list "sh" "-c" (string-append "kill -0 " (number->string pid)))
                  :stdout  'discard
                  :stderr  'discard
                  :timeout 5
                ) ;run
              ) ;code
             ) ;
          (= code 0)
        ) ;let
      ) ;if
    ) ;define

    ;; 读 jobs.json 为 vector；缺失/损坏返回空 vector。
    (define (%read-jobs file)
      (guard (e (#t #()))
        (let ((data (call-with-input-file file (lambda (p) (read-json p)))))
          (if (vector? data) data #())
        ) ;let
      ) ;guard
    ) ;define

    ;; 单行展示串：过长截断。
    (define (%truncate-display s)
      (if (> (string-length s) 80) (string-append (substring s 0 77) "...") s)
    ) ;define

    ;; argv 向量 → 单行展示串：空格连接（旧版登记无 cmd 字段时的降级）。
    (define (%argv->string argv)
      (%truncate-display
        (string-join
          (map (lambda (x) (if (string? x) x (object->string x))) (vector->list argv))
          " "
        ) ;string-join
      ) ;%truncate-display
    ) ;define

    ;; 条目展示串：优先用登记的可读命令名（第 5 列，bash 文本），
    ;; 旧版 4 列登记降级为 argv 空格连接。
    (define (%entry-display entry)
      (if (and (>= (vector-length entry) 5) (string? (vector-ref entry 4)))
        (%truncate-display (vector-ref entry 4))
        (%argv->string (vector-ref entry 2))
      ) ;if
    ) ;define

    ;; 逐项处理：对每个登记项先探测存活，确认存活后立即显示该行
    ;; 并 flush（“正在处理这个”），紧接着对该 pid 调 process-kill-tree。
    ;; 探测/显示/回收逐项交替，用户实时看到清理进度。
    ;; 已自然退出的项不显示；单个 pid 回收异常不影响其余项。
    (define (%kill-jobs! term jobs)
      (let ((show? (standard-terminal? term)) (header? #f))
        (for-each
          (lambda (entry)
            (let ((pid (vector-ref entry 0)) (argv (vector-ref entry 2)))
              (when (and (integer? pid) (vector? argv) (%pid-alive? pid))
                (when (and show? (not header?))
                  (terminal-write term "\r\nKilling background jobs:\r\n")
                  (set! header? #t)
                ) ;when
                (when show?
                  (terminal-write term
                    (string-append "  " (number->string pid) ": " (%entry-display entry) "\r\n")
                  ) ;terminal-write
                  (terminal-flush term)
                ) ;when
                (catch #t (lambda () (process-kill-tree pid)) (lambda args #f))
              ) ;when
            ) ;let
          ) ;lambda
          jobs
        ) ;for-each
        (when header?
          (terminal-flush term)
        ) ;when
      ) ;let
    ) ;define

    ;; 退出时清理本会话后台任务：逐项探测→显示→回收。
    ;; 在标准终端执行，任何异常都不影响退出。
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
