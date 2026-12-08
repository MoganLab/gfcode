;; sh-group 分组重定向
;; 验证 { A; B; } 整组共享重定向目标的 bash 语义：目标在重定向建立时
;; 截断一次，组内各命令按序追加，不因命令顺序不同而丢失 stdout/stderr。
;;
;; 语法
;; ----
;; (sh-stem-eval (bash->sh-stem "{ A; B; } 2> f"))
;; (sh-stem-eval (bash->sh-stem "{ A; B; } > f 2> g"))
;;
;; 参数
;; ----
;; stem : pair?  含 sh-err/sh-out/sh-append 包裹 sh-group 的 sh-stem AST。
;;
;; 返回值
;; -----
;; integer? 分组退出码（末条命令的退出码）。分组重定向的文件在入口
;; 截断一次，组内后续命令对同一目标追加；stderr 重定向不影响 stdout
;; 回显，stdout 重定向不影响 stderr 回显。

(import (scheme base)
  (scheme file)
  (scheme read)
  (liii check)
  (liii os)
  (liii string)
  (liii gfsh eval)
  (liii gfsh parser)
) ;import

(check-set-mode! 'report-failed)

;; 派生 gf sh 依赖项目根的 gfproject.json 工具注册（同
;; sh-pipe-group-test.scm）：gf test 的 cwd 是 domain 根，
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

(define (read-file-text path)
  (call-with-input-file path
    (lambda (p)
      (let loop
        ((acc '()))
        (let ((ln (read-line p)))
          (if (eof-object? ln) (reverse acc) (loop (cons ln acc)))
        ) ;let
      ) ;let
    ) ;lambda
  ) ;call-with-input-file
) ;define

(define (cleanup-files files)
  (for-each (lambda (f) (when (file-exists? f) (delete-file f))) files)
) ;define

;; 行列表中是否存在含 sub 的行（外部命令 stdout 不经 Scheme 端口，
;; 故只能间接验证它未误入 stderr 文件）。

(define (lines-contain? lines sub)
  (find (lambda (ln) (string-contains ln sub)) lines)
) ;define

(define group-err "gfsh_group_redirect_err.txt")

(define group-out "gfsh_group_redirect_out.txt")

(let ((orig-dir (getcwd)) (root (find-project-root)))
  (when root
    (dynamic-wind (lambda () (chdir root))
      (lambda ()
        ;; 回归（原报错点）：{ ls .missing; printf 'after\n'; } 2>err.txt。
        ;; ls 的 stderr 必须进入文件，printf 的 stdout 照常回显终端。
        (cleanup-files (list group-err))
        (check
          (with-output-to-string
            (lambda ()
              (sh-stem-eval (bash->sh-stem (string-append "{ ls .missing; printf 'after\\n'; } 2>" group-err)
                            ) ;bash->sh-stem
              ) ;sh-stem-eval
            ) ;lambda
          ) ;with-output-to-string
          =>
          ""
        ) ;check
        (check (lines-contain? (read-file-text group-err) "after") => #f)
        (check (pair? (read-file-text group-err)) => #t)
        (cleanup-files (list group-err))

        ;; 交换顺序：{ printf 'before\n'; ls .missing; } >out.txt 2>err.txt。
        ;; stdout 进 out.txt，stderr 进 err.txt，终端无输出。
        (cleanup-files (list group-out group-err))
        (check
          (with-output-to-string
            (lambda ()
              (sh-stem-eval (bash->sh-stem (string-append "{ printf 'before\\n'; ls .missing; } >"
                                             group-out " 2>" group-err
                                           ) ;string-append
                            ) ;bash->sh-stem
              ) ;sh-stem-eval
            ) ;lambda
          ) ;with-output-to-string
          =>
          ""
        ) ;check
        (check (read-file-text group-out) => '("before"))
        (check (pair? (read-file-text group-err)) => #t)
        (cleanup-files (list group-out group-err))

        ;; 全成功命令：组内多条 stdout 按序落盘，不互相覆盖。
        (cleanup-files (list group-out))
        (check (sh-stem-eval (bash->sh-stem (string-append "{ printf 'one\\n'; printf 'two\\n'; } >" group-out)
                             ) ;bash->sh-stem
               ) ;sh-stem-eval
          =>
          0
        ) ;check
        (check (read-file-text group-out) => '("one" "two"))
        (cleanup-files (list group-out))

        ;; 分组 >> 追加：不抹掉既有内容。
        (cleanup-files (list group-out))
        (call-with-output-file group-out (lambda (p) (display "seed\n" p)))
        (check (sh-stem-eval (bash->sh-stem (string-append "{ printf 'a\\n'; printf 'b\\n'; } >>" group-out))
               ) ;sh-stem-eval
          =>
          0
        ) ;check
        (check (read-file-text group-out) => '("seed" "a" "b"))
        (cleanup-files (list group-out))
      ) ;lambda
      (lambda () (chdir orig-dir) (cleanup-files (list group-out group-err)))
    ) ;dynamic-wind
  ) ;when
) ;let

(check-report)
