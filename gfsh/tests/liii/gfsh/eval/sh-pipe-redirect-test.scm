;; sh-pipe 成员重定向
;; 验证管道成员可被重定向包裹（> >> 2> 2>&1 < <<），每级重定向按 bash
;; 语义折算为该级子进程 I/O 选项。
;;
;; 语法
;; ----
;; (sh-stem-eval '(sh-pipe 成员 ...))
;;
;; 参数
;; ----
;; 成员 : pair?
;; 简单命令，或被 sh-out/sh-append/sh-err/sh-in 包裹的简单命令；
;; sh-group 分组成员见 sh-pipe-group-test.scm。
;;
;; 返回值
;; -----
;; integer? 管道退出码（首个失败级的退出码，全成功为 0）。
;; 成员 > f / >> f 的 stdout 落盘、不再喂下游（下游收到空输入）；
;; 成员 2> f 的 stderr 落盘、不直通终端；成员 < f / heredoc 的输入来自
;; 文件或字符串而非上游管道；管道外层 2> / < 作为缺省下发给每一级，
;; 成员自带的同名重定向优先；同一目标文件被多级写入时首级截断、其余追加。
;; 成员内层为组合子（sh-and 等，sh-group 除外）时抛 value-error。
;; KEY=VAL cmd 前缀赋值作为普通管道成员执行，环境仅传给该级子进程。

(import (scheme base)
  (scheme file)
  (scheme read)
  (srfi srfi-1)
  (liii check)
  (liii os)
  (liii tempfile)
  (liii gfsh eval)
  (liii gfsh parser)
) ;import

(check-set-mode! 'report-failed)

;; 读文件全部行；文件不存在时返回空表，便于统一断言。

(define (read-lines-if-exists f)
  (if (file-exists? f)
    (call-with-input-file f
      (lambda (p)
        (let loop
          ((acc '()))
          (let ((ln (read-line p)))
            (if (eof-object? ln) (reverse acc) (loop (cons ln acc)))
          ) ;let
        ) ;let
      ) ;lambda
    ) ;call-with-input-file
    '()
  ) ;if
) ;define

(define (cleanup-files files)
  (for-each (lambda (f) (when (file-exists? f) (delete-file f))) files)
) ;define

;; 字符串是否含某字符（避免引入 srfi-13 依赖）。

(define (has-char? s ch)
  (let loop
    ((i 0))
    (cond ((= i (string-length s)) #f)
          ((char=? (string-ref s i) ch) #t)
          (else (loop (+ i 1)))
    ) ;cond
  ) ;let
) ;define

;; 透传 stdin 到 stdout 的下游命令（内存管道逐级串联的观察点）。

(define pass-through
  '(python3 "-c" "import sys; sys.stdout.write(sys.stdin.read())")
) ;define

(with-temp-dir
  (lambda (dir)
    (let ((orig-dir (getcwd)))
      (dynamic-wind (lambda () (chdir dir))
        (lambda ()

          ;; 回归（原报错点）：cat file 2>/dev/null | head -n 2。
          ;; 首级 stderr 被丢弃（不得报「管道成员不支持重定向或组合子包裹」），
          ;; stdout 正常喂下游，head 照常截断。
          (let ((src "gfsh_pipe_redir_src.txt") (out "gfsh_pipe_redir_head.txt"))
            (cleanup-files (list src out))
            (call-with-output-file src (lambda (p) (display "L1\nL2\nL3\n" p)))
            (check
              (sh-stem-eval
                (list 'sh-out
                  out
                  (list 'sh-pipe (list 'sh-err "/dev/null" (list 'cat src)) '(head "-n"
                                                                               "2"))
                ) ;list
              ) ;sh-stem-eval
              =>
              0
            ) ;check
            (check (read-lines-if-exists out) => '("L1" "L2"))
            ;; /dev/null 不得在 cwd 下落成垃圾文件
            (check (file-exists? "dev/null") => #f)
            (cleanup-files (list src out))
          ) ;let

          ;; 成员 2> f：stderr 落盘，不进管道也不直通；stdout 仍喂下游。
          (let ((errf "gfsh_pipe_redir_err.txt") (out "gfsh_pipe_redir_errout.txt"))
            (cleanup-files (list errf out))
            (check
              (sh-stem-eval
                (list 'sh-out
                  out
                  (list 'sh-pipe
                    (list 'sh-err
                      errf
                      '(python3 "-c"
                         "import sys; sys.stdout.write('O' + chr(10)); sys.stderr.write('E' + chr(10))")
                    ) ;list
                    pass-through
                  ) ;list
                ) ;list
              ) ;sh-stem-eval
              =>
              0
            ) ;check
            (check (read-lines-if-exists errf) => '("E"))
            (check (read-lines-if-exists out) => '("O"))
            (cleanup-files (list errf out))
          ) ;let

          ;; 成员 > f：该级 stdout 落盘，下游收到空输入（bash 语义）。
          (let ((mid "gfsh_pipe_redir_mid.txt") (out "gfsh_pipe_redir_midout.txt"))
            (cleanup-files (list mid out))
            (check
              (sh-stem-eval (list 'sh-out
                              out
                              (list 'sh-pipe
                                '(printf "upstream-data\n")
                                (list 'sh-out mid pass-through)
                                pass-through
                              ) ;list
                            ) ;list
              ) ;sh-stem-eval
              =>
              0
            ) ;check
            (check (read-lines-if-exists mid) => '("upstream-data"))
            (check (read-lines-if-exists out) => '())
            (cleanup-files (list mid out))
          ) ;let

          ;; 成员 >> f：追加写入，且覆盖写的外层重定向不得串成 append 模式。
          (let ((mid "gfsh_pipe_redir_app.txt"))
            (cleanup-files (list mid))
            (call-with-output-file mid (lambda (p) (display "old\n" p)))
            (check
              (sh-stem-eval (list 'sh-pipe (list 'sh-append mid '(printf "new\n")) pass-through)
              ) ;sh-stem-eval
              =>
              0
            ) ;check
            (check (read-lines-if-exists mid) => '("old" "new"))
            (cleanup-files (list mid))
          ) ;let

          ;; 成员 < f：输入来自文件，覆盖上游管道输入（bash 语义）。
          (let ((src "gfsh_pipe_redir_in.txt") (out "gfsh_pipe_redir_inout.txt"))
            (cleanup-files (list src out))
            (call-with-output-file src (lambda (p) (display "from-file\n" p)))
            (check
              (sh-stem-eval (list 'sh-out
                              out
                              (list 'sh-pipe '(printf "from-upstream\n") (list 'sh-in src pass-through))
                            ) ;list
              ) ;sh-stem-eval
              =>
              0
            ) ;check
            (check (read-lines-if-exists out) => '("from-file"))
            (cleanup-files (list src out))
          ) ;let

          ;; 成员 heredoc（<<）：输入为字符串内容，同样优先于上游管道输入。
          (let ((out "gfsh_pipe_redir_heredoc.txt"))
            (cleanup-files (list out))
            (check
              (sh-stem-eval
                (list 'sh-out
                  out
                  (list 'sh-pipe
                    '(printf "ignored\n")
                    (list 'sh-in '(sh-heredoc "here-doc\n") pass-through)
                  ) ;list
                ) ;list
              ) ;sh-stem-eval
              =>
              0
            ) ;check
            (check (read-lines-if-exists out) => '("here-doc"))
            (cleanup-files (list out))
          ) ;let

          ;; 同一成员多重定向（2> e > o）：两个槽位互不冲突，各自生效。
          (let ((errf "gfsh_pipe_redir_multi_e.txt") (mid "gfsh_pipe_redir_multi_o.txt"))
            (cleanup-files (list errf mid))
            (check
              (sh-stem-eval
                (list 'sh-pipe
                  (list 'sh-err
                    errf
                    (list 'sh-out
                      mid
                      '(python3 "-c"
                         "import sys; sys.stdout.write('O' + chr(10)); sys.stderr.write('E' + chr(10))")
                    ) ;list
                  ) ;list
                  pass-through
                ) ;list
              ) ;sh-stem-eval
              =>
              0
            ) ;check
            (check (read-lines-if-exists errf) => '("E"))
            (check (read-lines-if-exists mid) => '("O"))
            (cleanup-files (list errf mid))
          ) ;let

          ;; 同槽位重复重定向（>> f > f）：bash 取最后一个（AST 外层），
          ;; 内层整段丢弃，故为覆盖写而非追加。
          (let ((mid "gfsh_pipe_redir_dup.txt"))
            (cleanup-files (list mid))
            (call-with-output-file mid (lambda (p) (display "old\n" p)))
            (check
              (sh-stem-eval
                (list 'sh-pipe
                  (list 'sh-out mid (list 'sh-append mid '(printf "new\n")))
                  pass-through
                ) ;list
              ) ;sh-stem-eval
              =>
              0
            ) ;check
            (check (read-lines-if-exists mid) => '("new"))
            (cleanup-files (list mid))
          ) ;let

          ;; 管道外层 2> f：每一级 stderr 都写入同一文件（共享 fd，不互相截断）。
          (let ((errf "gfsh_pipe_redir_outer_e.txt"))
            (cleanup-files (list errf))
            (check
              (sh-stem-eval (list 'sh-err
                              errf
                              (list 'sh-pipe
                                '(python3 "-c"
                                   "import sys; sys.stderr.write('E1' + chr(10))")
                                '(python3 "-c"
                                   "import sys; sys.stderr.write('E2' + chr(10))")
                              ) ;list
                            ) ;list
              ) ;sh-stem-eval
              =>
              0
            ) ;check
            (check (read-lines-if-exists errf) => '("E1" "E2"))
            (cleanup-files (list errf))
          ) ;let

          ;; 管道外层 < f：只作用于首级，下游输入仍来自上游 stdout。
          (let ((src "gfsh_pipe_redir_outer_in.txt") (out "gfsh_pipe_redir_outer_inout.txt"))
            (cleanup-files (list src out))
            (call-with-output-file src (lambda (p) (display "outer-in\n" p)))
            (check
              (sh-stem-eval (list 'sh-out out (list 'sh-in src (list 'sh-pipe pass-through pass-through)))
              ) ;sh-stem-eval
              =>
              0
            ) ;check
            (check (read-lines-if-exists out) => '("outer-in"))
            (cleanup-files (list src out))
          ) ;let

          ;; 成员自带 2> f 优先于管道外层 2> g：该级 stderr 进 f，其余级进 g。
          (let ((own "gfsh_pipe_redir_own_e.txt") (outer "gfsh_pipe_redir_outer_e2.txt"))
            (cleanup-files (list own outer))
            (check
              (sh-stem-eval
                (list 'sh-err
                  outer
                  (list 'sh-pipe
                    (list 'sh-err
                      own
                      '(python3 "-c"
                         "import sys; sys.stderr.write('OWN' + chr(10))")
                    ) ;list
                    '(python3 "-c"
                       "import sys; sys.stderr.write('OUTER' + chr(10))")
                  ) ;list
                ) ;list
              ) ;sh-stem-eval
              =>
              0
            ) ;check
            (check (read-lines-if-exists own) => '("OWN"))
            (check (read-lines-if-exists outer) => '("OUTER"))
            (cleanup-files (list own outer))
          ) ;let

          ;; 成员 2>/dev/null：stderr 丢弃，不得报非法 :stderr 值，也不建 dev/null。
          (let ((out "gfsh_pipe_redir_devnull.txt"))
            (cleanup-files (list out))
            (check
              (sh-stem-eval
                (list 'sh-out
                  out
                  (list 'sh-pipe
                    (list 'sh-err
                      "/dev/null"
                      '(python3 "-c"
                         "import sys; sys.stdout.write('O' + chr(10)); sys.stderr.write('E' + chr(10))")
                    ) ;list
                    pass-through
                  ) ;list
                ) ;list
              ) ;sh-stem-eval
              =>
              0
            ) ;check
            (check (read-lines-if-exists out) => '("O"))
            (check (file-exists? "dev/null") => #f)
            (cleanup-files (list out))
          ) ;let

          ;; bash 文本入口同样生效（解析层生成同样的重定向包裹节点）。
          (let ((out "gfsh_pipe_redir_text.txt"))
            (cleanup-files (list out))
            (check (sh-stem-eval (bash->sh-stem (string-append "printf \"L1\\nL2\\nL3\\n\" 2>/dev/null | head -n 2 > " out)
                                 ) ;bash->sh-stem
                   ) ;sh-stem-eval
              =>
              0
            ) ;check
            (check (read-lines-if-exists out) => '("L1" "L2"))
            (check (file-exists? "dev/null") => #f)
            (cleanup-files (list out))
          ) ;let

          ;; KEY=VAL cmd 2>&1 | cmd：前缀赋值传入该级环境，stderr 合并后喂下游。
          ;; 原缺陷把 env 节点误判为组合子，报「管道成员不支持组合子包裹」。
          (let ((out "gfsh_pipe_env_out.txt"))
            (cleanup-files (list out))
            (check (sh-stem-eval (bash->sh-stem (string-append "GFSH_PIPE_ENV=env-value python3 -c \"import os, sys; "
                                                  "sys.stdout.write(os.environ['GFSH_PIPE_ENV'] + chr(10)); "
                                                  "sys.stderr.write('merged' + chr(10))\" 2>&1 | "
                                                  "python3 -c \"import sys; sys.stdout.write(sys.stdin.read())\" > "
                                                  out
                                                ) ;string-append
                                 ) ;bash->sh-stem
                   ) ;sh-stem-eval
              =>
              0
            ) ;check
            ;; stdout/stderr 合并后的相对顺序取决于缓冲，不固定。
            (let ((lines (read-lines-if-exists out)))
              (check (length lines) => 2)
              (check (member "env-value" lines) => '("env-value"))
              (check (pair? (member "merged" lines)) => #t)
            ) ;let
            (cleanup-files (list out))
          ) ;let

          ;; 裸 env | cmd：无参数 env 按 POSIX 打印当前环境，派生真实 env 二进制，
          ;; 输出经管道喂给下游。原缺陷在 env 无参数时报「管道成员缺少命令」。
          (let ((out "gfsh_pipe_bare_env_out.txt"))
            (cleanup-files (list out))
            (check (sh-stem-eval (bash->sh-stem (string-append "env | python3 -c \""
                                                  "import sys; open('" out
                                                  "','w').write(sys.stdin.read())\""
                                                ) ;string-append
                                 ) ;bash->sh-stem
                   ) ;sh-stem-eval
              =>
              0
            ) ;check
            (let ((lines (read-lines-if-exists out)))
              ;; 环境非空，且每行均为 KEY=VAL 形式（含 =）。
              (check (> (length lines) 0) => #t)
              (check (every (lambda (ln) (has-char? ln #\=)) lines) => #t)
            ) ;let
            (cleanup-files (list out))
          ) ;let

          ;; 成员内层是组合子：无法映射为单级子进程，仍报可读 value-error。
          (check-catch 'value-error
            (sh-stem-eval '(sh-pipe (printf "hi") (sh-and (true) (false))))
          ) ;check-catch
          (check-catch 'value-error
            (sh-stem-eval
              '(sh-pipe (printf "hi")
                 (sh-out "gfsh_pipe_redir_bad.txt" (sh-and (true) (false))))
            ) ;sh-stem-eval
          ) ;check-catch
          (check (file-exists? "gfsh_pipe_redir_bad.txt") => #f)
        ) ;lambda
        (lambda () (chdir orig-dir))
      ) ;dynamic-wind
    ) ;let
  ) ;lambda
) ;with-temp-dir

(check-report)
