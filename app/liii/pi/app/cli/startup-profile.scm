;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License.
;;

;; TUI 启动性能剖析（PI_STARTUP_PROFILE）
;;
;; 排查 TUI 启动慢问题：仅在 PI_STARTUP_PROFILE=on/1/true/yes（大小写、首尾
;; 空白不敏感）开启，默认关闭，零开销、零输出，对正常使用与 CI 无影响。
;;
;; 开启后按阶段计时（墙钟毫秒，current-monotonic-millis），经 (liii logging)
;; 落盘到 ~/.gf/agent/logs/pi-startup-YYYY-MM-DD.log，格式：
;;   [phase=<name> ms=<n>]
;; 起止各一条。任何 I/O 异常静默忽略，绝不影响启动本身。

(define-library (liii pi app cli startup-profile)
  (export pi-startup-profile? pi-startup-phase pi-startup-timer)
  (import (scheme base)
    (scheme process-context)
    (scheme char)
    (liii string)
    (liii logging)
    (liii date-time)
    (liii path)
  ) ;import
  (begin

    ;; 开关：PI_STARTUP_PROFILE 为 off/0/false/no（大小写、首尾空白不敏感）视为关闭；
    ;; 其余任何非空取值视为开启。
    (define (pi-startup-profile?)
      (let ((v (get-environment-variable "PI_STARTUP_PROFILE")))
        (and (string? v)
          (not (string-null? (string-trim-both v)))
          (not (member (string-downcase (string-trim-both v)) '("off" "0"
                                                                "false" "no")))
        ) ;and
      ) ;let
    ) ;define

    ;; 启动剖析日志目录：与 pi-log-dir 同源（~/.gf/agent/logs）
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

    ;; 幂等确保日志目录存在（失败静默，后续写入会被整体 catch 兜住）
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

    ;; 写一行剖析日志，异常静默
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

    ;; 从现在计到调用回调时；未开启时不读取时钟。
    (define (pi-startup-timer name)
      (and (pi-startup-profile?)
        (let ((start (current-monotonic-millis)))
          (lambda ()
            (%startup-log-line
              (string-append "[phase="
                name
                " ms="
                (number->string (- (current-monotonic-millis) start))
                "]"
              ) ;string-append
            ) ;%startup-log-line
          ) ;lambda
        ) ;let
      ) ;and
    ) ;define

    ;; 阶段计时器：记录 thunk 的墙钟耗时（毫秒）并落盘。
    ;; 未开启剖析时直接调用 thunk，无任何额外开销。
    (define (pi-startup-phase name thunk)
      (let ((finish (pi-startup-timer name)))
        (if finish
          (begin
            (%startup-log-line (string-append "[phase=" name " begin]"))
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
