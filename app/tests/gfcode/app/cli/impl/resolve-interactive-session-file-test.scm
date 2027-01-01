;; resolve-interactive-session-file
;; 将交互式 CLI 的显式 --session 参数解析为已存在的会话文件路径。
;;
;; 语法
;; ----
;; (resolve-interactive-session-file parsed)
;;
;; 参数
;; ----
;; parsed : alist
;; 解析后的命令行参数。
;;
;; 返回值
;; ----
;; (or string #f)
;; 解析后的会话文件路径；未指定 --session 时为 #f；无法解析时抛出 value-error。

(import (scheme base)
  (scheme process-context)
  (liii check)
  (liii path)
  (liii shutil)
  (liii os)
  (liii pi code core session-manager)
  (gfcode app cli impl)
) ;import

(check-set-mode! 'report-failed)

(check-false (resolve-interactive-session-file '()))

(let* ((dir (path->string (path-join (path-temp-dir) "test-cli-explicit-session")))
       (sdir (path-join dir "sessions"))
       (file (path->string (path-join sdir "2026-10-02T00-00-00-000Z_abcd1234.jsonl")))
       (cfg-dir (path->string (path-join dir "config")))
       (agent-dir (path->string (path-join dir "agent")))
       (saved-dir (get-environment-variable "PI_CODING_AGENT_SESSION_DIR"))
       (saved-cfg-dir (get-environment-variable "GF_CONFIG_DIR"))
       (saved-agent-dir (get-environment-variable "PI_CODING_AGENT_DIR"))
      ) ;
  (when (file-exists? dir)
    (rmtree dir)
  ) ;when
  (path-mkdir sdir :parents #t :exist-ok #t)
  (path-mkdir cfg-dir :parents #t :exist-ok #t)
  (path-mkdir agent-dir :parents #t :exist-ok #t)
  (save-session-header! file "abcd1234" "2026-10-02T00:00:00.000Z" dir)
  (dynamic-wind (lambda ()
                  (putenv "PI_CODING_AGENT_SESSION_DIR" (path->string sdir))
                  (putenv "GF_CONFIG_DIR" cfg-dir)
                  (putenv "PI_CODING_AGENT_DIR" agent-dir)
                ) ;lambda
    (lambda ()
      (check (resolve-interactive-session-file '((session-file . "abcd1234")))
        =>
        file
      ) ;check
      (check
        (resolve-interactive-session-file `((session-file . ,file)))
        =>
        file
      ) ;check
      (check-catch 'value-error
        (resolve-interactive-session-file '((session-file
                                              . "./missing-dir/nope.jsonl"))
        ) ;resolve-interactive-session-file
      ) ;check-catch
      (check-catch 'value-error
        (resolve-interactive-session-file '((session-file . "unknown-id")
                                            (continue . #t))
        ) ;resolve-interactive-session-file
      ) ;check-catch
      (check (map path->string (path-glob sdir "*.jsonl")) => (list file))
    ) ;lambda
    (lambda ()
      (if saved-dir
        (putenv "PI_CODING_AGENT_SESSION_DIR" saved-dir)
        (unsetenv "PI_CODING_AGENT_SESSION_DIR")
      ) ;if
      (if saved-cfg-dir
        (putenv "GF_CONFIG_DIR" saved-cfg-dir)
        (unsetenv "GF_CONFIG_DIR")
      ) ;if
      (if saved-agent-dir
        (putenv "PI_CODING_AGENT_DIR" saved-agent-dir)
        (unsetenv "PI_CODING_AGENT_DIR")
      ) ;if

      (rmtree dir)
    ) ;lambda
  ) ;dynamic-wind
) ;let*

(check-report)
