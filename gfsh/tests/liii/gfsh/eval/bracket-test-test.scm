;; [ 内建命令
;; `[` 是 test 命令的别名，`]` 仅是末尾必填的装饰参数。gfsh 在 Windows 上
;; 没有独立 `[` 二进制，故以 builtin 实现：去掉末尾 `]` 后转交 test 命令执行。
;; 验证 true/false 分支、常用 test 运算符、缺尾 `]` 的报错（对齐 bash），
;; 以及 type/command -v 对 `[` 的 builtin 登记。
;;
;; 语法
;; ----
;; (sh-stem-eval '([ arg ... "]"))
;;
;; 参数
;; ----
;; arg : string?
;; test 命令的参数（如 "1" "=" "1"、"-n" "hi"）；末尾必须为 "]"。
;;
;; 返回值
;; -----
;; integer?
;; 条件成立返回 0，不成立返回 1；缺尾 "]" 返回 2。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii os)
  (liii string)
  (liii gfsh eval)
  (liii gfsh parser)
  (liii gfsh lookup)
) ;import

(check-set-mode! 'report-failed)

;; 捕获 (退出码 . stdout)

(define (run-stem stem)
  (let ((code #f))
    (let ((out (with-output-to-string (lambda () (set! code (sh-stem-eval stem))))))
      (cons code out)
    ) ;let
  ) ;let
) ;define

;; 捕获 (退出码 . stderr)

(define (run-stem-stderr stem)
  (let ((saved *stderr*) (code #f))
    (dynamic-wind (lambda () (set! *stderr* (open-output-string)))
      (lambda ()
        (set! code (sh-stem-eval stem))
        (cons code (get-output-string *stderr*))
      ) ;lambda
      (lambda () (set! *stderr* saved))
    ) ;dynamic-wind
  ) ;let
) ;define

;; 1. 字符串相等：成立 0，不成立 1（对齐 test）
(check (run-stem '([ "1" "=" "1" "]")) => (cons 0 ""))
(check (run-stem '([ "1" "=" "2" "]")) => (cons 1 ""))

;; 2. -n / -z：非空/空串判定
(check (run-stem '([ "-n" "hi" "]")) => (cons 0 ""))
(check (run-stem '([ "-n" "" "]")) => (cons 1 ""))
(check (run-stem '([ "-z" "" "]")) => (cons 0 ""))
(check (run-stem '([ "-z" "hi" "]")) => (cons 1 ""))

;; 3. 经 bash 文本解析后的同语义（parser 把 [ 当普通命令首词，
;;    cmd-sym 为符号 [，末尾 ] 作为普通参数）
(check (run-stem (bash->sh-stem "[ 1 = 1 ]")) => (cons 0 ""))
(check (run-stem (bash->sh-stem "[ 1 = 2 ]")) => (cons 1 ""))
;; issue #236：带引号的 != 右操作数不得与运算符粘连成 "!=b"
(check (run-stem (bash->sh-stem "[ \"a\" != \"b\" ]")) => (cons 0 ""))
(check (run-stem (bash->sh-stem "[ \"a\" != \"a\" ]")) => (cons 1 ""))
(check (run-stem (bash->sh-stem "test \"a\" != \"b\"")) => (cons 0 ""))

;; 4. 缺尾 "]"：对齐 bash，stderr 报 `[: missing `]'`，退出码 2
(let ((res (run-stem-stderr '([ "1" "=" "1"))))
  (check (car res) => 2)
  (check (cdr res) => "gfsh: [: missing `]'\n")
) ;let
;; 只有 "[" 无参数：同样缺尾 "]"
(let ((res (run-stem-stderr '([))))
  (check (car res) => 2)
  (check (string-contains? (cdr res) "missing `]'") => #t)
) ;let

;; 5. 退出码参与 sh-and / sh-if 控制流
(check (sh-stem-eval '(sh-and ([ "1" "=" "1" "]") (echo "yes"))) => 0)
(check (sh-stem-eval '(sh-and ([ "1" "=" "2" "]") (echo "no"))) => 1)
(check (sh-stem-eval '(sh-if ([ "-n" "x" "]") (echo "truthy") (echo "falsy")))
  =>
  0
) ;check

;; 6. type / command -v 登记 `[` 为 shell builtin
(check (run-stem '(type "[")) => (cons 0 "[ is a shell builtin\n"))
(check (run-stem '(command "-v" "[")) => (cons 0 "[\n"))

;; 7. test 二进制缺失时提示安装 uutils-coreutils（仅在 test 未安装时检验，
;;    已装则正常执行、不触发 not found 路径，避免环境依赖使测试起伏）
(when (and (os-windows?) (null? (find-executables-in-path "test" #f)))
  (let ((res (run-stem-stderr '([ "1" "=" "1" "]"))))
    (check (car res) => 127)
    (check-true (string-contains? (cdr res) "scoop install main/uutils-coreutils"))
  ) ;let
) ;when

(check-report)
