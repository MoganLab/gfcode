;;
;; Ported from @earendil-works/pi-coding-agent (https://github.com/earendil-works/pi)
;; Original work Copyright (c) 2025 Mario Ortiz Manero / Earendil Works
;; Goldfish Scheme port Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi code core tools bash)
  (import (scheme base)
    (scheme file)
    (scheme inexact)
    (scheme time)
    (liii string)
    (liii list)
    (liii os)
    (liii sys)
    (liii path)
    (liii either)
    (liii subprocess)
    (liii tui text-width)
    (liii pi code utils shell)
    (liii pi code core tools read)
    (liii pi code core tools truncate)
    (liii pi code core tools bash gfsh)
    (liii pi code core tools bash process)
  ) ;import
  (export pi-bash-schema pi-execute-bash pi-bash-prepare pi-bash-format-result
    pi-find-bash-path pi-truncate-bash-output pi-bash-clean-output
    PI_MAX_TIMEOUT_SECONDS
  ) ;export
  (begin
    (define (%find-windows-bash)
      (let* ((bases
               (filter
                 (lambda (d) (and (string? d) (not (string-null? d))))
                 (list (getenv "ProgramFiles")
                   (getenv "LOCALAPPDATA")
                   (getenv "ProgramFiles(x86)")
                   "C:\\Program Files"
                   "C:\\Program Files (x86)"
                 ) ;list
               ) ;filter
             ) ;bases
             (candidates
               (append
                 (fold-right
                   (lambda (d acc)
                     (cons (string-append d "\\Git\\bin\\bash.exe")
                       (cons (string-append d "\\Git\\usr\\bin\\bash.exe") acc)
                     ) ;cons
                   ) ;lambda
                   '()
                   bases
                 ) ;fold-right
                 (list "bash.exe" "bash")
               ) ;append
             ) ;candidates
            ) ;
        (or
          (find
            (lambda (c) (or (member c '("bash" "bash.exe")) (file-exists? c)))
            candidates
          ) ;find
          "bash"
        ) ;or
      ) ;let*
    ) ;define

    (define (%find-posix-bash)
      (cond ((file-exists? "/bin/bash") "/bin/bash")
            ((file-exists? "/usr/bin/bash") "/usr/bin/bash")
            (else "bash")
      ) ;cond
    ) ;define

    (define (pi-find-bash-path . maybe-os)
      (if
        (eq? (if (null? maybe-os) (if (os-windows?) 'windows 'posix) (car maybe-os))
          'windows
        ) ;eq?
        (%find-windows-bash)
        (%find-posix-bash)
      ) ;if
    ) ;define

    ;; 哨兵值：用于区分「关键字未提供」与「显式传入 #f」
    (define %unset-opt (list 'unset))

    (define PI_MAX_TIMEOUT_SECONDS 2147483.647)

    (define (pi-bash-schema . maybe-default-timeout)
      (let* ((def-timeout
               (if (and (pair? maybe-default-timeout)
                     (number? (car maybe-default-timeout))
                     (> (car maybe-default-timeout) 0)
                   ) ;and
                 (car maybe-default-timeout)
                 600
               ) ;if
             ) ;def-timeout
             (desc (string-append "Timeout in seconds (optional, defaults to "
                     (number->string def-timeout)
                     "s)"
                   ) ;string-append
             ) ;desc
            ) ;
        (list (cons "type" "object")
          (cons "properties"
            (list (cons "command"
                    (list (cons "type" "string") (cons "description" "Shell command to execute"))
                  ) ;cons
              (cons "timeout" (list (cons "type" "number") (cons "description" desc)))
            ) ;list
          ) ;cons
          (cons "required" #("command"))
        ) ;list
      ) ;let*
    ) ;define

    (define (%keyword-value key opts default)
      (let loop
        ((rest opts))
        (cond ((null? rest) default)
              ((and (pair? (car rest)) (pair? (caar rest)) (assq key (car rest)))
               (cdr (assq key (car rest)))
              ) ;
              ((and (pair? (car rest)) (eq? (caar rest) key)) (cdar rest))
              ((and (pair? (cdr rest)) (eq? (car rest) key)) (cadr rest))
              ((null? (cdr rest)) default)
              (else (loop (cddr rest)))
        ) ;cond
      ) ;let
    ) ;define

    (define (pi-truncate-bash-output text . totals)
      (let ((trunc (pi-truncate-tail text)))
        (let* ((window-total (pi-trunc-result-total-lines trunc))
               (total (if (pair? totals) (car totals) window-total))
              ) ;
          (if (and (not (pi-trunc-result-truncated trunc)) (= total window-total))
            text
            (let* ((out-lines (pi-trunc-result-output-lines trunc))
                   (start (+ (- total out-lines) 1))
                   (tail
                     (if
                       (and (pi-trunc-result-truncated trunc)
                         (not (eq? (pi-trunc-result-truncated-by trunc) 'lines))
                       ) ;and
                       " (50.0KB limit).]"
                       ".]"
                     ) ;if
                   ) ;tail
                  ) ;
              (string-append (pi-trunc-result-content trunc)
                (if (pi-trunc-result-last-line-partial? trunc)
                  (string-append "\n\n[Showing last "
                    (pi-format-size (pi-trunc-result-output-bytes trunc))
                    " of line "
                    (number->string total)
                    ".]"
                  ) ;string-append
                  (string-append "\n\n[Showing lines "
                    (number->string start)
                    "-"
                    (number->string total)
                    " of "
                    (number->string total)
                    tail
                  ) ;string-append
                ) ;if
              ) ;string-append
            ) ;let*
          ) ;if
        ) ;let*
      ) ;let
    ) ;define

    (define (%bash-now-ms)
      (* 1000.0 (/ (current-jiffy) (jiffies-per-second)))
    ) ;define

    ;; 上游 Bash 工具按 100ms 节流发送累计输出快照。
    (define %bash-update-throttle-ms 100)

    ;; 同步路径与异步路径（async-bash.scm）对齐的尾部滚动窗口大小：
    ;; 仅保留用于展示/清理/截断的尾部内容，避免大输出或持续输出命令
    ;; 把全文无上限累积在内存里导致 RSS 单调上涨直至 OOM。
    (define %output-tail-chars (* 100 1024))

    ;; 对齐上游 bash-executor appendText：
    ;; sanitizeBinaryOutput(stripAnsi(rawText)).replace(/\r/g, "")
    ;; 即：剥 ANSI（CSI+OSC）、删控制字符、删 \r，保留 \t\n
    (define (pi-bash-clean-output raw)
      (string-replace (sanitize-binary-output (strip-ansi raw)) "\r" "")
    ) ;define

    ;; 基于 (liii subprocess) 公开的 run-streaming-chunks 实现流式执行：
    ;; stdout/stderr 合并到同一管道，按原始字节块收集输出，
    ;; 并按 100ms 节流回调累计文本快照。
    ;; 返回值：(values 清理后的尾部文本 退出码 累计总行数)，超时强杀时
    ;; 退出码为 -1；check-abort 谓词为真时杀进程树并返回退出码 -2
    ;; （aborted）。
    ;; 后台流式执行：累计文本保留原始字节的【尾部滚动窗口】
    ;; （%output-tail-chars），回调与返回值都是清理后的窗口文本；
    ;; 另以 total-bytes/total-lines 计数器记录全量规模，供结算截断
    ;; 提示使用，不再依赖全文长度（对齐 async-bash.scm）。
    ;; 清理只在通过 100ms 节流后才执行（高频字节块不触发挥霍性的全量
    ;; 清理，否则大输出流式时 CPU 会飙升）；每次对窗口内容重新清理，
    ;; 跨块不完整转义序列在下一帧自愈（等效上游 splitIncompleteAnsiSuffix）；
    ;; 结算路径只做一次全量清理（clean 同时用于最终帧与返回值）。
    ;; 滚动窗口使内存占用有上界（O(window) 而非 O(总输出)），
    ;; string-append 也只在窗口规模上发生，消除无上限累积导致的 OOM。
    (define (%run-bash-streaming exec-argv cwd timeout on-update check-abort)
      (let* ((text "") (last-update 0) (last-raw "") (total-bytes 0) (total-lines 0))
        (define (send-update! force?)
          (let ((now (%bash-now-ms)))
            (when
              (and (not (string=? text last-raw))
                (or force? (>= (- now last-update) %bash-update-throttle-ms))
              ) ;and
              (on-update (pi-bash-clean-output text))
              (set! last-raw text)
              (set! last-update now)
            ) ;when
          ) ;let
        ) ;define
        (define (append-chunk! chunk)
          (when (and (string? chunk) (not (string-null? chunk)))
            (let* ((merged (string-append text chunk)) (len (string-length merged)))
              (set! text
                (if (> len %output-tail-chars)
                  (substring merged (- len %output-tail-chars) len)
                  merged
                ) ;if
              ) ;set!
              (set! total-bytes (+ total-bytes (pi-byte-length chunk)))
              (set! total-lines (+ total-lines (string-count chunk #\newline)))
              (send-update! #f)
            ) ;let*
          ) ;when
        ) ;define
        (let* ((ret (pi-run-command-chunks exec-argv cwd timeout append-chunk! check-abort))
               ;; 结算只做一次全量清理：clean 同时用于最终帧与返回值，
               ;; 不再经 send-update! 先清理一遍（中止/完成路径曾双次全量
               ;; 清理，MB 级输出时数百毫秒到秒级）；最终帧仅在文本自
               ;; 上帧变化时发射（与 send-update! 的变化门控一致）
               (clean (pi-bash-clean-output text))
               ;; 较早的行可能已从尾窗丢弃，截断提示采用流式累计的总行数；
               ;; 若尾窗不以换行结尾，最后一条不完整行单独计为 1 行
               ;; （与 async-bash.scm 的 %make-outcome 一致）。
               (final-lines
                 (if (and (> (string-length text) 0) (not (string-ends? text "\n")))
                   (+ total-lines 1)
                   total-lines
                 ) ;if
               ) ;final-lines
              ) ;
          (when (not (string=? text last-raw))
            (on-update clean)
          ) ;when
          (cond ((eq? ret 'aborted) (values clean -2 final-lines))
                ((eq? ret #f) (values clean -1 final-lines))
                (else (values clean ret final-lines))
          ) ;cond
        ) ;let*
      ) ;let*
    ) ;define

    ;; 结算格式化：输入为已清理文本（各执行路径自行完成唯一一次全量清理，
    ;; 流式路径在 %run-bash-streaming、捕获路径在调用点），此处只做
    ;; 截断与错误状态拼装，不再重复清理
    (define (%format-bash-result clean-text exit-code timeout is-gfsh? . totals)
      (let* ((text (apply pi-truncate-bash-output clean-text totals))
             (trimmed (string-trim-both text))
            ) ;
        (if (= exit-code 0)
          (values text #f)
          (let ((msg
                  (cond ((= exit-code -2) "Command aborted")
                        ((= exit-code -1)
                         (string-append (if is-gfsh?
                                          "gfsh execution error: Command timed out after "
                                          "Command timed out after "
                                        ) ;if
                           (number->string timeout)
                           " seconds"
                         ) ;string-append
                        ) ;
                        (else (string-append (if is-gfsh?
                                               "gfsh execution error: Command exited with code "
                                               "Command exited with code "
                                             ) ;if
                                (number->string exit-code)
                              ) ;string-append
                        ) ;else
                  ) ;cond
                ) ;msg
               ) ;
            (values (if (string-null? trimmed) msg (string-append text "\n\n" msg)) #t)
          ) ;let
        ) ;if
      ) ;let*
    ) ;define

    (define (%run-and-format-bash exec-argv cwd timeout on-update check-abort is-gfsh?)
      (if (or on-update check-abort)
        (let-values (((text code total-lines)
                      (%run-bash-streaming exec-argv
                        cwd
                        timeout
                        (or on-update (lambda (text) #f))
                        check-abort
                      ) ;%run-bash-streaming
                     ) ;
                    ) ;
          ;; 流式路径已维护累计总行数（尾窗可能丢弃了较早的行），
          ;; 传入以使截断提示展示真实行数范围，对齐 async-bash.scm。
          (%format-bash-result text code timeout is-gfsh? total-lines)
        ) ;let-values
        (let ((res (run-either exec-argv
                     :cwd     cwd
                     :stdin   'null
                     :stdout  'capture
                     :stderr  'stdout
                     :timeout timeout
                   ) ;run-either
              ) ;res
             ) ;
          (if (either-right? res)
            (%format-bash-result (pi-bash-clean-output (to-right res)) 0 timeout is-gfsh?)
            (let ((err (to-left res)))
              (%format-bash-result (pi-bash-clean-output (process-error-stdout err))
                (process-error-code err)
                timeout
                is-gfsh?
              ) ;%format-bash-result
            ) ;let
          ) ;if
        ) ;let
      ) ;if
    ) ;define

    (define (pi-bash-format-result clean-text exit-code timeout is-gfsh? . totals)
      (apply %format-bash-result clean-text exit-code timeout is-gfsh? totals)
    ) ;define

    (define (%validate-timeout raw-arg)
      (cond
       ((or (not (finite? raw-arg)) (<= raw-arg 0))
        (error 'error "Invalid timeout: must be a finite number of seconds")
       ) ;
       ((> raw-arg PI_MAX_TIMEOUT_SECONDS)
        (error 'error
          (string-append "Invalid timeout: maximum is "
            (number->string PI_MAX_TIMEOUT_SECONDS)
            " seconds"
          ) ;string-append
        ) ;error
       ) ;
       (else raw-arg)
      ) ;cond
    ) ;define

    (define (%effective-bash-timeout args raw-default)
      (let* ((def-timeout (if (and (number? raw-default) (> raw-default 0)) raw-default 600))
             (has-timeout? (or (assoc "timeout" args) (assoc 'timeout args)))
            ) ;
        (if has-timeout? (%validate-timeout (cdr has-timeout?)) def-timeout)
      ) ;let*
    ) ;define

    (define (pi-bash-prepare args raw-default gfsh?)
      (let* ((timeout (%effective-bash-timeout args raw-default))
             (command (pi-arg-ref args "command"))
            ) ;
        (unless (string? command)
          (error 'error "command must be a string")
        ) ;unless
        (if gfsh?
          (let ((check-res (pi-gfsh-parse-and-check-safety command)))
            (case (car check-res)
                  ((parse-error)
                   (values #f timeout (string-append "gfsh parse error: " (cdr check-res)))
                  ) ;
                  ((exec-error)
                   (values #f timeout (string-append "gfsh execution error: " (cdr check-res)))
                  ) ;
                  (else (values (pi-make-gfsh-exec-argv command) timeout #f))
            ) ;case
          ) ;let
          (values (list (pi-find-bash-path) "-c" command) timeout #f)
        ) ;if
      ) ;let*
    ) ;define

    (define (pi-execute-bash args . opts)
      (let* ((timed-out? (%keyword-value :timed-out? opts #f))
             (cwd (%keyword-value :cwd opts (getcwd)))
             (raw-def (%keyword-value :timeout opts 600))
             (raw-gfsh (%keyword-value :gfsh? opts %unset-opt))
             (gfsh? (if (eq? raw-gfsh %unset-opt) (current-pi-bash-gfsh) raw-gfsh))
             (check-abort (%keyword-value :check-abort opts #f))
             (on-update (%keyword-value :on-update opts #f))
            ) ;
        (if timed-out?
          (let* ((timeout (%effective-bash-timeout args raw-def))
                 (msg (string-append "Command timed out after " (number->string timeout) " seconds")
                 ) ;msg
                ) ;
            (values (if gfsh? (string-append "gfsh execution error: " msg) msg) #t)
          ) ;let*
          (begin
            (when (and on-update (not (procedure? on-update)))
              (error 'type-error "on-update must be a procedure")
            ) ;when
            (when (and check-abort (not (procedure? check-abort)))
              (error 'type-error "check-abort must be a procedure")
            ) ;when
            (let-values (((exec-argv effective-timeout immediate-error)
                          (pi-bash-prepare args raw-def gfsh?)
                         ) ;
                        ) ;
              (if immediate-error
                (values immediate-error #t)
                (%run-and-format-bash exec-argv cwd effective-timeout on-update
                  check-abort gfsh?
                ) ;%run-and-format-bash
              ) ;if
            ) ;let-values
          ) ;begin
        ) ;if
      ) ;let*
    ) ;define

  ) ;begin
) ;define-library
