;; gf 作为普通外部命令派生
;; 验证 gf 始终按外部命令派生子进程（可作管道成员），脚本文件执行交给外部
;; gf sh；gfsh 子shell 标记不是合法管道成员（见 sh-stem-eval-test.scm）。
;;
;; 语法
;; ----
;; (sh-stem-eval '(gf "sh" "script.sh.stem"))
;; (sh-stem-eval '(sh-pipe (gf "sh" "--help") (python3 "-c" "...")))
;;
;; 参数
;; ----
;; 见 sh-stem-eval-test.scm。
;;
;; 返回值
;; -----
;; integer? 退出码：gf sh 已注册时脚本执行与 --help 管道返回 0，
;; 脚本文件不存在时返回 1。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii os)
  (liii path)
  (liii tempfile)
  (liii gfsh eval)
) ;import

(check-set-mode! 'report-failed)

;; 外部 gf 的项目级工具注册只看 cwd 下的 gfproject.json（不向上查找），
;; 而 gf test 把 cwd 设为 domain 根（gfsh/）；派生 gf sh 前先切到项目根，
;; 使无用户级注册的 CI 环境也能解析到本仓库 tools/sh 的 sh 子命令。

(define (find-project-root)
  (let loop
    ((dirs '("." ".." "../.." "../../..")))
    (cond ((null? dirs) #f)
          ((file-exists? (string-append (car dirs) "/gfproject.json")) (car dirs))
          (else (loop (cdr dirs)))
    ) ;cond
  ) ;let
) ;define

(with-temp-dir
  (lambda (dir)
    (let ((orig-dir (getcwd))
          (root (find-project-root))
          (script (path->string (path-join dir "script.sh.stem")))
          (help-out (path->string (path-join dir "help-pipe.txt")))
         ) ;
      (when root
        (dynamic-wind (lambda () (chdir root))
          (lambda ()
            ;; 脚本文件不存在：外部 gf sh（run-gfsh-cli）报错返回 1
            (check
              (sh-stem-eval (list 'gf "sh" (path->string (path-join dir "missing.sh.stem"))))
              =>
              1
            ) ;check
            (call-with-output-file script (lambda (p) (write '(echo "from-file") p)))
            (check (sh-stem-eval (list 'gf "sh" script)) => 0)
            ;; 回归（原报错点）：gf sh --help 作普通外部命令参与管道，应成功退出 0
            (check
              (sh-stem-eval (list 'sh-out
                              help-out
                              '(sh-pipe (gf "sh" "--help")
                                 (python3 "-c"
                                   "import sys; sys.stdout.write(sys.stdin.read())"))
                            ) ;list
              ) ;sh-stem-eval
              =>
              0
            ) ;check
            (check (file-exists? help-out) => #t)
            (call-with-input-file help-out
              (lambda (p)
                (let ((ln (read-line p)))
                  (check (and (string? ln) (> (string-length ln) 0)) => #t)
                ) ;let
              ) ;lambda
            ) ;call-with-input-file
          ) ;lambda
          (lambda () (chdir orig-dir))
        ) ;dynamic-wind
      ) ;when
    ) ;let
  ) ;lambda
) ;with-temp-dir

;; 回归：gf 始终是普通外部命令，可出现在管道任何位置，不得报
;; "管道成员不支持重定向或组合子包裹"（gf --version 为 goldfish 本体
;; 子命令，不依赖项目级工具注册）。
(with-temp-file
  (lambda (out)
    (check
      (sh-stem-eval (list 'sh-out
                      out
                      '(sh-pipe (gf "--version")
                         (python3 "-c"
                           "import sys; sys.stdout.write(sys.stdin.read())"))
                    ) ;list
      ) ;sh-stem-eval
      =>
      0
    ) ;check
    (call-with-input-file out
      (lambda (p)
        (let ((ln (read-line p)))
          (check (and (string? ln) (> (string-length ln) 0)) => #t)
        ) ;let
      ) ;lambda
    ) ;call-with-input-file
  ) ;lambda
  "gfsh-gf-pipe-"
  ".txt"
) ;with-temp-file

(check-report)
