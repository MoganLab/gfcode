;; sh-stem-eval 交互 stdin 隔离
;; 无显式输入时不继承宿主 stdin：POSIX 用 guarded stdin，实际读取交互
;; stdin 的命令报 io-error；Windows 上 goldfish 18.11.76 的 guard 哨兵
;; 探测失效，退回 null（立即 EOF），读取 stdin 的命令拿到空串而非挂起。
;;
;; 语法
;; ----
;; (sh-stem-eval stem)
;;
;; 参数
;; ----
;; 见 sh-stem-eval-test.scm。
;;
;; 返回值
;; -----
;; integer? 退出码；POSIX 上命令实际读取交互 stdin 时抛 io-error，
;; 文案含禁止原样重试与管道/重定向/命令专属选项的恢复建议，
;; 不暴露 sh-in、stem 等内部术语。

(import (scheme base)
  (scheme file)
  (scheme read)
  (liii check)
  (liii os)
  (liii gfsh eval)
) ;import

(check-set-mode! 'report-failed)

(define gfsh-stdin-msg
  (string-append "gfsh: interactive stdin is disabled to prevent indefinite blocking in the agent bash tool.\n"
    "Do not retry unchanged; provide input using a pipe or input redirection, or use a\n"
    "command-specific option such as `sudo -n` or `apt-get -y`, then retry."
  ) ;string-append
) ;define

(if (os-windows?)
  (begin
    (check (sh-stem-eval '(sh-out "gfsh_stdin_null.txt"
                            (python3 "-c"
                              "import sys; sys.stdout.write(repr(sys.stdin.read()))"))
           ) ;sh-stem-eval
      =>
      0
    ) ;check
    (check (call-with-input-file "gfsh_stdin_null.txt" read-line) => "''")
    (delete-file "gfsh_stdin_null.txt")
  ) ;begin
  (begin
    (check-catch 'io-error
      (sh-stem-eval '(python3 "-c" "import sys; sys.stdin.read()"))
    ) ;check-catch
    ;; R7RS guard：io-error 条件为 <error-object>，文案由 error-object-message
    ;; 提取；含禁止原样重试与恢复建议，不暴露内部术语。
    (define gfsh-stdin-cond
      (guard (e (#t e))
        (sh-stem-eval '(python3 "-c" "import sys; sys.stdin.read()"))
      ) ;guard
    ) ;define
    (check (error-object? gfsh-stdin-cond) => #t)
    (check (error-object-message gfsh-stdin-cond) => gfsh-stdin-msg)
    ;; 首级实际读取交互 stdin：同样报 io-error（而非挂起或静默 EOF）。
    (check-catch 'io-error
      (sh-stem-eval '(sh-pipe (python3 "-c" "import sys; sys.stdin.read()")
                       (python3 "-c" "import sys; sys.stdin.read()"))
      ) ;sh-stem-eval
    ) ;check-catch
  ) ;begin
) ;if

;; 不读取 stdin 的命令不受影响：git --version 正常执行。
(check (sh-stem-eval '(sh-out "gfsh_stdin_noread.txt" (git "--version"))) => 0)
(check (file-exists? "gfsh_stdin_noread.txt") => #t)
(delete-file "gfsh_stdin_noread.txt")

;; 未触发限制的外部命令失败：退出码与 stderr 原样保留，不改写为 I/O 异常。
(check (sh-stem-eval '(sh-err "gfsh_stdin_fail_err.txt"
                        (python3 "-c"
                          "import sys; sys.stderr.write('original-stderr'); sys.exit(3)"))
       ) ;sh-stem-eval
  =>
  3
) ;check
(check (call-with-input-file "gfsh_stdin_fail_err.txt" read-line)
  =>
  "original-stderr"
) ;check
(delete-file "gfsh_stdin_fail_err.txt")

;; 显式 stdin 文件与 heredoc 不受默认隔离影响。
(call-with-output-file "gfsh_stdin_source.txt"
  (lambda (p) (display "file-data" p))
) ;call-with-output-file
(check
  (sh-stem-eval '(sh-out "gfsh_stdin_file_out.txt"
                   (sh-in "gfsh_stdin_source.txt"
                     (python3 "-c"
                       "import sys; sys.stdout.write(sys.stdin.read())")))
  ) ;sh-stem-eval
  =>
  0
) ;check
(check (call-with-input-file "gfsh_stdin_file_out.txt" read-line)
  =>
  "file-data"
) ;check
(delete-file "gfsh_stdin_source.txt")
(delete-file "gfsh_stdin_file_out.txt")
(check
  (sh-stem-eval '(sh-out "gfsh_stdin_heredoc_out.txt"
                   (sh-in (sh-heredoc "heredoc-data")
                     (python3 "-c"
                       "import sys; sys.stdout.write(sys.stdin.read())")))
  ) ;sh-stem-eval
  =>
  0
) ;check
(check (call-with-input-file "gfsh_stdin_heredoc_out.txt" read-line)
  =>
  "heredoc-data"
) ;check
(delete-file "gfsh_stdin_heredoc_out.txt")

;; 多级管道：只有首级面向宿主的输入端受隔离限制，B/C 从上一级 stdout
;; 正常读取；大输出（超过管道缓冲区）不死锁。
(check
  (sh-stem-eval '(sh-out "gfsh_pipe_multi.txt"
                   (sh-pipe (printf "p\nq\n")
                     (python3 "-c"
                       "import sys; sys.stdout.write(sys.stdin.read())")
                     (python3 "-c"
                       "import sys; sys.stdout.write(sys.stdin.read())")))
  ) ;sh-stem-eval
  =>
  0
) ;check
(check (call-with-input-file "gfsh_pipe_multi.txt" read-line) => "p")
(delete-file "gfsh_pipe_multi.txt")

(check
  (sh-stem-eval '(sh-out "gfsh_pipe_big.txt"
                   (sh-pipe (python3 "-c" "print('x' * 200000)")
                     (python3 "-c"
                       "import sys; print(len(sys.stdin.read().strip()))")))
  ) ;sh-stem-eval
  =>
  0
) ;check
(check (call-with-input-file "gfsh_pipe_big.txt" read-line) => "200000")
(delete-file "gfsh_pipe_big.txt")

(check-report)
