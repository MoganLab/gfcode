;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;

;; TUI 跨会话 prompt 历史的来源目录解析：与 worker 落盘共用
;; resolve-session-dir 的解析结果，不新增第二套会话目录规则。
(define-library (gfcode app cli prompt-history-dir)
  (export pi-prompt-history-session-dir)
  (import (scheme base)
    (scheme process-context)
    (liii path)
    (liii pi code cli args)
    (liii pi code config)
    (liii pi code core session-manager)
  ) ;import
  (begin

    ;; --session-dir / PI_CODING_AGENT_SESSION_DIR / settings.sessionDir 覆盖
    ;; 都随 resolve-session-dir 自动生效；--no-session 与 --no-prompt-history
    ;; 时返回 #f（交互层据此不读盘，Arrow Up 与关闭前完全一致）。
    ;; 配置解析失败降级为 #f：TUI 照常启动，只是没有跨会话历史。
    (define (pi-prompt-history-session-dir parsed)
      (if (or (pi-args-ref parsed 'no-session) (pi-args-ref parsed 'no-prompt-history))
        #f
        (catch #t
          (lambda ()
            (let ((cfg (augment-pi-config (resolve-pi-config parsed (get-environment-variables))
                         parsed
                       ) ;augment-pi-config
                  ) ;cfg
                 ) ;
              (resolve-session-dir parsed cfg (path->string (path-cwd)))
            ) ;let
          ) ;lambda
          (lambda args #f)
        ) ;catch
      ) ;if
    ) ;define

  ) ;begin
) ;define-library
