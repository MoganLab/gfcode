;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License.
;;
;; TUI 启动性能剖析（PI_STARTUP_PROFILE）
;;
;; 排查 TUI 启动慢问题：仅在 PI_STARTUP_PROFILE=on/1/true/yes（大小写、首尾
;; 空白不敏感）开启，默认不写启动剖析日志。
;;
;; 开启后按阶段计时（墙钟毫秒，current-monotonic-millis），经 (liii logging)
;; 落盘到 ~/.gf/agent/logs/pi-startup-YYYY-MM-DD.log，格式：
;;   [phase=<name> ms=<n>]
;; 起止各一条。任何 I/O 异常静默忽略，绝不影响启动本身。

(define-library (gfcode app cli startup-profile)
  (export pi-startup-profile? pi-startup-phase pi-startup-timer
    with-pi-startup-report
  ) ;export
  (import (scheme base)
    (scheme process-context)
    (scheme char)
    (liii string)
    (liii logging)
    (liii date-time)
    (liii path)
  ) ;import
  (begin

    (define (%enabled? name)
      (let ((v (get-environment-variable name)))
        (and (string? v)
          (member (string-downcase (string-trim-both v)) '("on" "1" "true" "yes"))
          #t
        ) ;and
      ) ;let
    ) ;define

    (define (pi-startup-profile?)
      (%enabled? "PI_STARTUP_PROFILE")
    ) ;define

    (define %record-phase (make-parameter #f))

    (define (with-pi-startup-report run)
      (if (%enabled? "PI_STARTUP_TIME")
        (let ((rows '()))
          (parameterize
            ((%record-phase
               (lambda (name ms)
                 (set! rows (cons (string-append name ": " (number->string ms) " ms") rows))
               ) ;lambda
             ) ;%record-phase
            ) ;
            (run (lambda () (reverse rows)))
          ) ;parameterize
        ) ;let
        (run #f)
      ) ;if
    ) ;define

    (define (%startup-log-dir)
      (path-join (path-expanduser (path "~/.gf/agent")) "logs")
    ) ;define

    (define (%startup-log-file)
      (path-join (%startup-log-dir)
        (string-append "pi-startup-"
          (date->iso-8601 (timestamp-date (current-system-timestamp)))
          ".log"
        ) ;string-append
      ) ;path-join
    ) ;define

    (define *startup-log-dir-ready?* #f)
    (define (%startup-log-ensure-dir!)
      (unless *startup-log-dir-ready?*
        (catch #t
          (lambda ()
            (path-mkdir (%startup-log-dir) :parents #t :exist-ok #t)
            (set! *startup-log-dir-ready?* #t)
          ) ;lambda
          (lambda args (set! *startup-log-dir-ready?* #f))
        ) ;catch
      ) ;unless
    ) ;define

    (define (%startup-log-line line)
      (catch #t
        (lambda ()
          (%startup-log-ensure-dir!)
          (log-set-level! DEBUG)
          (log-set-file-handler! (%startup-log-file))
          (log-info line)
          (log-flush!)
          (log-set-callback! (lambda (msg) #f))
        ) ;lambda
        (lambda args #f)
      ) ;catch
    ) ;define

    (define (pi-startup-timer name)
      (let ((file? (pi-startup-profile?)) (record (%record-phase)))
        (and (or file? record)
          (let ((start (current-monotonic-millis)))
            (lambda ()
              (let ((ms (- (current-monotonic-millis) start)))
                (when record
                  (record name ms)
                ) ;when
                (when file?
                  (%startup-log-line (string-append "[phase=" name " ms=" (number->string ms) "]")
                  ) ;%startup-log-line
                ) ;when
              ) ;let
            ) ;lambda
          ) ;let
        ) ;and
      ) ;let
    ) ;define

    (define (pi-startup-phase name thunk)
      (let ((finish (pi-startup-timer name)))
        (if finish
          (begin
            (when (pi-startup-profile?)
              (%startup-log-line (string-append "[phase=" name " begin]"))
            ) ;when
            (let ((result (thunk)))
              (finish)
              result
            ) ;let
          ) ;begin
          (thunk)
        ) ;if
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
