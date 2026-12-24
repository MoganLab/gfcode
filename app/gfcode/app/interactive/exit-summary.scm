;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; 退出统计摘要：退出时读取最后一个 session，汇总时长 / 轮次 / 人类消息 /
;; 总 token / 缓存 token / 使用过的模型并打印回主屏。与 /session 命令共用
;; (liii pi code core session-stats)，仅在会话有助手回合时输出。
(define-library (gfcode app interactive exit-summary)
  (export pi-app-exit-summary pi-app-print-exit-summary!)
  (import (scheme base)
    (scheme file)
    (liii tui)
    (gfcode app interactive state)
    (liii pi code core session-stats)
  ) ;import
  (begin

    (define (pi-app-exit-summary app)
      (catch #t
        (lambda ()
          (let ((file (pi-app-session-file app)))
            (if (not (and (string? file) (file-exists? file)))
              #f
              (let ((stats (pi-get-session-stats file)))
                (if (> (pi-session-stats-assistant-messages stats) 0)
                  (pi-format-session-summary stats)
                  #f
                ) ;if
              ) ;let
            ) ;if
          ) ;let
        ) ;lambda
        (lambda args #f)
      ) ;catch
    ) ;define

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
