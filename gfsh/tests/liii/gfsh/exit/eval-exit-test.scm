;; eval-exit
;; exit 内建：从命令树任意嵌套深度立即终止当前 shell 边界，
;; 把退出码带回，后续命令不执行（对齐 bash exit）。
;;
;; 语法
;; ----
;; (eval-exit args)
;;
;; 参数
;; ----
;; args : list?
;; 已展开的字符串参数列表。空列表表示无参数 exit。
;;
;; 返回值
;; -----
;; 不返回。抛出 gfsh-exit 异常携带退出码，由 shell 边界捕获。
;; 退出码语义：无参数→0；N→N mod 256；非数字参数→2。

(import (scheme base)
  (scheme write)
  (scheme file)
  (liii check)
  (liii os)
  (liii path)
  (liii tempfile)
  (liii gfsh eval)
  (liii gfsh state)
  (liii gfsh parser)
) ;import
(check-set-mode! 'report-failed)

;; 基础：exit N 返回 N，后续命令不执行（sh-stem 参数一律为 string 字面量）
(check (sh-stem-eval '(exit "0")) => 0)
(check (sh-stem-eval '(exit "42")) => 42)
(check (sh-stem-eval '(sh-seq (echo "a") (exit "5") (echo "unreachable"))) => 5)

;; 无参数 exit 默认 0
(check (sh-stem-eval '(exit)) => 0)

;; N mod 256
(check (sh-stem-eval '(exit "256")) => 0)
(check (sh-stem-eval '(exit "257")) => 1)
(check (sh-stem-eval '(exit "-1")) => 255)

;; 非数字参数：退出码 2，stderr 报错
(check (sh-stem-eval '(exit "abc")) => 2)

;; 子 shell 隔离：( exit 42 ) 不外泄，外部继续
(check (sh-stem-eval '(gfsh (exit "42"))) => 42)
(check
  (sh-stem-eval '(sh-seq (gfsh (exit "42")) (echo "after")))
  =>
  0
) ;check
(check
  (sh-stem-eval '(sh-and (gfsh (exit "42")) (echo "after")))
  =>
  42
) ;check

(with-temp-dir
  (lambda (dir)
    (let ((subst-out (path->string (path-join dir "exit-subst.txt")))
          (type-out (path->string (path-join dir "exit-type.txt")))
         ) ;
      ;; 命令替换隔离：$(exit 42) 产出空字符串
      (check
        (sh-stem-eval
          (list 'sh-out subst-out '(printf (sh-concat "["
                                             (sh-cmd (exit "42"))
                                             "]")))
        ) ;sh-stem-eval
        =>
        0
      ) ;check
      (check (call-with-input-file subst-out (lambda (p) (read-line p))) => "[]")

      ;; 端到端：parser 把 exit 当普通命令解析，eval 接住
      ;; bash 文本 "exit 7" → sh-stem (exit "7") → 退出码 7
      (check (sh-stem-eval (bash->sh-stem "exit 7")) => 7)
      (check (sh-stem-eval (bash->sh-stem "echo a; exit 3; echo b")) => 3)
      ;; 子 shell 隔离（bash 文本入口）
      (check (sh-stem-eval (bash->sh-stem "( exit 42 ); echo after")) => 0)

      ;; type exit 报告为 shell builtin（type.scm 的 *type-builtins* 含 exit）
      (check (sh-stem-eval (list 'sh-out type-out '(type "exit"))) => 0)
      (check (call-with-input-file type-out (lambda (p) (read-line p)))
        =>
        "exit is a shell builtin"
      ) ;check
    ) ;let
  ) ;lambda
) ;with-temp-dir

(check-report)
