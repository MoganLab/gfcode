;; pi-prompt-history-session-dir
;; 解析 TUI 跨会话 prompt 历史的来源目录。
;;
;; 语法
;; ----
;; (pi-prompt-history-session-dir parsed)
;;
;; 参数
;; ----
;; parsed : alist 或 <pi-cli-args>
;; 解析后的命令行参数。
;;
;; 返回值
;; ----
;; string 或 #f
;; 会话目录路径（与 worker 落盘共用 resolve-session-dir 的解析结果，
;; --session-dir / PI_CODING_AGENT_SESSION_DIR / settings.sessionDir 覆盖均生效）；
;; --no-session 或 --no-prompt-history 时为 #f（交互层据此不读盘），
;; 配置解析失败同样降级为 #f。

(import (scheme base)
  (liii check)
  (liii path)
  (liii string)
  (liii tempfile)
  (liii pi code cli args)
  (gfcode app cli prompt-history-dir)
) ;import

(check-set-mode! 'report-failed)

(with-temp-dir
  (lambda (root)
    ;; 1. --no-session：不读盘
    (check (pi-prompt-history-session-dir (parse-pi-args '("--no-session"))) => #f)

    ;; 2. --no-prompt-history：关闭跨会话历史，同样不读盘
    (check (pi-prompt-history-session-dir (parse-pi-args '("--no-prompt-history")))
      =>
      #f
    ) ;check

    ;; 3. --session-dir：直接使用该目录（经 ~ 展开与 cwd 相对解析）
    (let ((dir (path->string (path-join root "session"))))
      (path-mkdir dir :parents #t :exist-ok #t)
      (let ((got (pi-prompt-history-session-dir (parse-pi-args (list "--session-dir" dir))))
           ) ;
        (check-true (and (string? got) (string-contains? got "session")))
      ) ;let
    ) ;let

    ;; 4. 默认：agent 目录下 sessions/<编码后的 cwd>，不新增第二套目录规则
    (let ((got (pi-prompt-history-session-dir (parse-pi-args '()))))
      (check-true (string? got))
      (check-true (string-contains? got "sessions"))
    ) ;let
  ) ;lambda
) ;with-temp-dir

(check-report)
