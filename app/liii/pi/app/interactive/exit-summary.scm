;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; 退出统计摘要：退出时读取最后一个 session，汇总时长 / 轮次 / 人类消息 /
;; 总 token / 缓存 token / 使用过的模型并打印回主屏。与 /session 命令共用
;; (liii pi code core session-stats)，仅在会话有助手回合时输出。
(define-library (liii pi app interactive exit-summary)
  (export pi-app-exit-summary pi-app-print-exit-summary!)
  (import (scheme base)
    (scheme file)
    (liii tui)
    (liii pi app interactive state)
    (liii pi code core session-stats)
    (liii pi code core session-manager)
  ) ;import
  (begin

    ;; 计算退出摘要文本：返回一行式统计，或 #f（无会话文件 / 无助手回合）。
    ;;
    ;; 会话文件取自 pi-app-session-file（--resume 启动或 /resume 切换后由
    ;; make-pi-app / session_resumed 记录）；为 #f 时（新建/--continue 启动）
    ;; 回退到 session-dir 内字典序最新的会话文件（与 worker --continue 同源）。
    ;; --no-session 或无助手回合时返回 #f，避免噪声。任何异常都返回 #f。
    (define (pi-app-exit-summary app)
      (catch #t
        (lambda ()
          (let* ((stored (pi-app-session-file app))
                 (sdir (pi-app-session-dir app))
                 (file (or (and (string? stored) (file-exists? stored) stored)
                         (and (string? sdir) (file-exists? sdir) (find-latest-session-file sdir))
                       ) ;or
                 ) ;file
                ) ;
            (if (not (and (string? file) (file-exists? file)))
              #f
              (let ((stats (pi-get-session-stats file)))
                ;; 仅当本轮确有助手回合时才生成摘要，避免空会话噪声
                (if (> (pi-session-stats-assistant-messages stats) 0)
                  (pi-format-session-summary stats)
                  #f
                ) ;if
              ) ;let
            ) ;if
          ) ;let*
        ) ;lambda
        (lambda args #f)
      ) ;catch
    ) ;define

    ;; 退出时打印最后一个 session 的统计摘要。仅标准终端执行，与
    ;; pi-app-print-transcript! 同样避免虚拟终端噪声；任何异常都不影响退出。
    (define (pi-app-print-exit-summary! app term)
      (when (standard-terminal? term)
        (let ((summary (pi-app-exit-summary app)))
          (when (string? summary)
            (terminal-write term (string-append "\r\n" summary "\r\n"))
            (terminal-flush term)
          ) ;when
        ) ;let
      ) ;when
    ) ;define

  ) ;begin
) ;define-library
