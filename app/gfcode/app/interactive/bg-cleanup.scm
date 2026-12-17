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
;; pid，对仍存活的进程调 process-kill-tree 回收。有登记项时先显示
;; “Killing background jobs:” header 并 flush（让用户立即看到清理开始），
;; 再逐项处理：探测存活后才打印 `check <pid>`（死进程完全静默，避免
;; jobs.json 堆积的已退出条目刷屏）；紧接着打印 `kill <pid>: <命令名>`
;; 并 flush 后 kill（kill 行带可读命令名：登记的 bash 文本，旧版登记降
;; 级 argv，便于排查）；process-kill-tree 成功返回 #t 则打印 `done <pid>`。
;; 无登记项时静默。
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

    ;; 本对话后台登记表路径：GF_SESSION_JOBS_FILE（gf pi 注入，每个对话唯一）
    ;; 优先，退而求 GF_SESSION_DIR 目录下的 jobs.json；都没有则不清理。
    ;; （gfsh 兜底到 shell 域根目录的 jobs.json 跨会话共享，退出清理
    ;; 只应处理本对话登记的进程，故无 session 上下文时不清理。）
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

    ;; 登记 pid 是否可安全回收：必须是正整数。process-kill-tree 的契约是
    ;; positive integer；0 / 负数在 POSIX 是进程组语义（kill -0 0 指向调用方
    ;; 自身进程组、-1 指向全部可信号进程），存活探测会误判为存活，随后广播
    ;; 信号可能杀掉 gf 自身乃至父 shell。浮点 pid 同样拒绝。
    (define (%safe-pid? pid)
      (and (integer? pid) (exact? pid) (> pid 0))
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

    ;; 条目形状是否可处理：必须是长度 >= 3 的 vector（pid started argv ...）。
    ;; jobs.json 可能被截断/手写/篡改，非数组条目（数字、字符串、对象）或
    ;; 短条目直接 vector-ref 会抛 type-error，中断整个 for-each 使其后登记
    ;; 项全部漏杀，故先校验形状再取列。
    (define (%entry-ok? entry)
      (and (vector? entry) (>= (vector-length entry) 3))
    ) ;define

    ;; 条目展示串：优先用登记的可读命令名（第 5 列，bash 文本），
    ;; 旧版 4 列登记降级为 argv 空格连接。
    (define (%entry-display entry)
      (if (and (>= (vector-length entry) 5) (string? (vector-ref entry 4)))
        (%truncate-display (vector-ref entry 4))
        (%argv->string (vector-ref entry 2))
      ) ;if
    ) ;define

    ;; 有登记项即先显示 header 并 flush（让用户立即看到清理开始），再逐项
    ;; 处理：探测存活后才打印 `check <pid>` 并 flush（死进程完全静默，避免
    ;; jobs.json 堆积的已退出条目刷屏）；紧接着打印 `kill <pid>: <命令名>`
    ;; 并 flush 后调 process-kill-tree（kill 行带可读命令名，便于排查）；
    ;; process-kill-tree 返回 #t（成功终止，含目标已退出的优雅情形）则打印
    ;; `done <pid>`，异常则不打印。无登记项时静默；类型不符的登记项跳过；
    ;; 单个 pid 回收异常不影响其余项。
    (define (%kill-jobs! term jobs)
      (let ((show? (standard-terminal? term)))
        (when (and show? (pair? jobs))
          (terminal-write term "\r\nKilling background jobs:\r\n")
          (terminal-flush term)
        ) ;when
        (for-each (lambda (entry) (%kill-entry! term show? entry)) jobs)
      ) ;let
    ) ;define

    ;; 处理单个登记项：形状不符直接跳过；其余步骤（存活探测、展示、回收）
    ;; 整体包 catch —— 探测命令 spawn 失败/超时等异常不得中断 for-each，
    ;; 保证单个条目失败不影响其余项回收。
    (define (%kill-entry! term show? entry)
      (when (%entry-ok? entry)
        (catch #t (lambda () (%kill-one! term show? entry)) (lambda args #f))
      ) ;when
    ) ;define

    ;; 存活项的展示与回收：check → kill（带可读命令名）→ done。
    (define (%kill-one! term show? entry)
      (let ((pid (vector-ref entry 0)) (argv (vector-ref entry 2)))
        (when (and (%safe-pid? pid) (vector? argv) (%pid-alive? pid))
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

    ;; 退出时清理本会话后台任务：先显示 header → 逐项探测→显示→回收。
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
