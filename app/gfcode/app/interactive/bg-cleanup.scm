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

    ;; 登记 pid 是否可安全回收：必须是正整数。process-kill-tree 的契约是
    ;; positive integer；0 / 负数在 POSIX 是进程组语义（kill 0 指向调用方自身
    ;; 进程组、-1 指向全部可信号进程），一旦进入回收就会对自身进程组广播
    ;; 信号，可能杀掉 gf 自身乃至父 shell。浮点 pid 同样拒绝。
    (define (%safe-pid? pid)
      (and (integer? pid) (exact? pid) (> pid 0))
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

    ;; 条目形状是否可处理：必须是长度 >= 3 的 vector（pid started argv ...）。
    ;; jobs.json 可能被截断/手写/篡改，非数组条目（数字、字符串、对象）或
    ;; 短条目直接 vector-ref 会抛 type-error，中断整个 for-each 使其后登记
    ;; 项全部漏杀，故先校验形状再取列。
    (define (%entry-ok? entry)
      (and (vector? entry) (>= (vector-length entry) 3))
    ) ;define

    ;; 条目展示串：优先用登记的可读命令名（第 5 列，bash 文本），旧版 4 列
    ;; 登记降级为 argv 空格连接；argv 非数组（登记被截断/手写）时降级为占位
    ;; 串 —— 展示信息缺失不得阻断回收。
    (define (%entry-display entry)
      (cond
       ((and (>= (vector-length entry) 5) (string? (vector-ref entry 4)))
        (%truncate-display (vector-ref entry 4))
       ) ;
       ((vector? (vector-ref entry 2)) (%argv->string (vector-ref entry 2)))
       (else "<argv unavailable>")
      ) ;cond
    ) ;define

    ;; 有登记项即先显示 header 并 flush（让用户立即看到清理开始），再逐项
    ;; 处理：合法 pid 打印 `check <pid>` 并 flush；紧接着打印
    ;; `kill <pid>: <命令名>` 并 flush 后调 process-kill-tree（kill 行带可读
    ;; 命令名，便于排查）；process-kill-tree 返回 #t（成功终止，含目标已退出
    ;; 的优雅情形）则打印 `done <pid>`，异常则不打印。无登记项时静默；类型
    ;; 不符的登记项跳过；单个 pid 回收异常不影响其余项。
    (define (%kill-jobs! term jobs)
      (let ((show? (standard-terminal? term)))
        (when (and show? (pair? jobs))
          (terminal-write term "\r\nKilling background jobs:\r\n")
          (terminal-flush term)
        ) ;when
        (for-each (lambda (entry) (%kill-entry! term show? entry)) jobs)
      ) ;let
    ) ;define

    ;; 处理单个登记项：形状不符直接跳过；其余步骤（PID 校验、展示、回收）
    ;; 整体包 catch，保证单个条目失败不影响其余项回收。
    (define (%kill-entry! term show? entry)
      (when (%entry-ok? entry)
        (catch #t (lambda () (%kill-one! term show? entry)) (lambda args #f))
      ) ;when
    ) ;define

    ;; 合法登记项的展示与回收：check → kill（带可读命令名）→ done。
    ;; 回收的前置条件只有 pid 合法：argv 仅用于展示，登记被截断或手写导致
    ;; argv 非数组时也必须回收。已退出或不存在的 pid 由 process-kill-tree
    ;; 幂等处理，无需外部命令探测。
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

    ;; 退出时清理本会话后台任务：先显示 header → 逐项校验→显示→回收。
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
