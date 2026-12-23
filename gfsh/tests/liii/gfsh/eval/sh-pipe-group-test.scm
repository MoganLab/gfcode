;; sh-pipe 分组成员
;; 验证 { A; B; } 分组可作为管道任意一级的成员：整组交给 gf sh 子进程
;; 执行（bash 管道成员子 shell 语义），stdout 喂下游，cd/变量变更不外泄。
;;
;; 语法
;; ----
;; (sh-stem-eval (bash->sh-stem "{ A; B; } | cmd"))
;; (sh-stem-eval (bash->sh-stem "cmd | { A; B; }"))
;;
;; 参数
;; ----
;; 成员 : pair?  简单命令、重定向包裹的简单命令，或 sh-group 分组节点。
;;
;; 返回值
;; -----
;; integer? 管道退出码（首个失败级的退出码，全成功为 0）。
;; 分组成员的整组 stdout 作为该级输出喂下游；分组内 cd/变量变更在
;; 子进程执行，不影响宿主 cwd 与变量表。

(import (scheme base)
  (scheme file)
  (scheme read)
  (liii check)
  (liii os)
  (liii string)
  (liii path)
  (liii tempfile)
  (liii gfsh eval)
  (liii gfsh parser)
  (liii gfsh state)
) ;import

(check-set-mode! 'report-failed)

;; 派生 gf sh 依赖项目根的 gfproject.json 工具注册（同
;; gf-external-command-test.scm）：gf test 的 cwd 是 domain 根，
;; 先切到项目根再执行，结束后恢复。

(define (find-project-root)
  (let loop
    ((dirs '("." ".." "../.." "../../..")))
    (cond ((null? dirs) #f)
          ((file-exists? (string-append (car dirs) "/gfproject.json")) (car dirs))
          (else (loop (cdr dirs)))
    ) ;cond
  ) ;let
) ;define

(define pass-through
  '(python3 "-c" "import sys; sys.stdout.write(sys.stdin.read())")
) ;define

(define (bash-path path)
  (string-replace path "\\" "/")
) ;define

(with-temp-dir
  (lambda (dir)
    (let ((orig-dir (getcwd))
          (root (find-project-root))
          (left (bash-path (path->string (path-join dir "left.txt"))))
          (right (bash-path (path->string (path-join dir "right.txt"))))
          (multi (path->string (path-join dir "multi.txt")))
         ) ;
      (when root
        (dynamic-wind (lambda () (chdir root))
          (lambda ()
            ;; 回归（原报错点）：{ printf 'abc\n'; } | tr 'a-z' 'A-Z'，
            ;; 不得报「管道成员不支持组合子包裹」，整组输出喂下游。
            (check (sh-stem-eval (bash->sh-stem (string-append "{ printf 'abc\\n'; } | tr 'a-z' 'A-Z' > \"" left "\"")
                                 ) ;bash->sh-stem
                   ) ;sh-stem-eval
              =>
              0
            ) ;check
            (check (call-with-input-file left (lambda (p) (read-line p))) => "ABC")

            ;; 分组在管道右侧：printf 'abc\n' | { tr 'a-z' 'A-Z'; }。
            (check (sh-stem-eval (bash->sh-stem (string-append "printf 'abc\\n' | { tr 'a-z' 'A-Z'; } > \"" right "\"")
                                 ) ;bash->sh-stem
                   ) ;sh-stem-eval
              =>
              0
            ) ;check
            (check (call-with-input-file right (lambda (p) (read-line p))) => "ABC")

            ;; 多条命令的分组：整组 stdout（含内建 echo）按序喂下游。
            (check
              (sh-stem-eval
                (list 'sh-out
                  multi
                  (list 'sh-pipe '(sh-group (echo "one") (echo "two")) pass-through)
                ) ;list
              ) ;sh-stem-eval
              =>
              0
            ) ;check
            (call-with-input-file multi
              (lambda (p) (check (read-line p) => "one") (check (read-line p) => "two"))
            ) ;call-with-input-file

            ;; 分组成员的退出码：末条命令失败经 pipefail 语义传出。
            (check
              (sh-stem-eval '(sh-pipe (sh-group (true) (false)) (true)))
              =>
              1
            ) ;check

            ;; bash 管道成员在子 shell 执行：分组内 cd/变量变更不外泄。
            (let ((dir-before (getcwd)))
              (check
                (sh-stem-eval '(sh-pipe (sh-group (cd "..")
                                          (sh-set "GFSH_PIPE_GROUP_VAR" "leak"))
                                 (true))
                ) ;sh-stem-eval
                =>
                0
              ) ;check
              (check (getcwd) => dir-before)
              (check (getenv "GFSH_PIPE_GROUP_VAR") => #f)
            ) ;let
          ) ;lambda
          (lambda () (chdir orig-dir))
        ) ;dynamic-wind
      ) ;when
    ) ;let
  ) ;lambda
) ;with-temp-dir

(check-report)
