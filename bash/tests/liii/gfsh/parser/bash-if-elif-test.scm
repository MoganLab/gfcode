;; bash->sh-stem
;; 将 bash if/elif 链解析为嵌套 sh-if 语法树：elif 展开为嵌套 sh-if
;; 作为 else 分支，与 bash 语义等价，guard/执行层无需新增节点类型。
;;
;; 语法
;; ----
;; (bash->sh-stem text)
;;
;; 参数
;; ----
;; text : string?
;; 含 if/elif 语法的 bash 命令行源码字符串。
;;
;; 返回值
;; -----
;; pair?
;; (sh-if cond then else) 节点，elif 分支为嵌套 sh-if；缺 'then'/
;; 'elif'/'else'/'fi' 等语法错误抛异常。

(import (scheme base) (liii check) (liii gfsh parser))

(check-set-mode! 'report-failed)

;; elif 展开为嵌套 sh-if（作为 else 分支），与 bash 语义等价
(check (bash->sh-stem "if false; then echo a; elif true; then echo b; fi")
  =>
  '(sh-if (false) (echo "a") (sh-if (true) (echo "b") (noop)))
) ;check
(check (bash->sh-stem "if false; then echo a; elif false; then echo b; else echo c; fi"
       ) ;bash->sh-stem
  =>
  '(sh-if (false) (echo "a") (sh-if (false) (echo "b") (echo "c")))
) ;check
;; 多行 elif 链：条件带 || 组合，块终止符前的换行由 skip-semi 吃掉
(check (bash->sh-stem (string-append "if [ x = a ]; then\n  echo A\n"
                        "elif [ x = b ] || [ x = c ]; then\n  echo B\n"
                        "else\n  echo C\nfi"
                      ) ;string-append
       ) ;bash->sh-stem
  =>
  '(sh-if ([ "x" "=" "a" "]")
     (echo "A")
     (sh-if (sh-or ([ "x" "=" "b" "]") ([ "x" "=" "c" "]"))
       (echo "B")
       (echo "C")))
) ;check
;; elif 在参数位仍是普通词（与 then/else 等一致）
(check (bash->sh-stem "echo elif") => '(echo "elif"))
;; test 的裸 "=" 运算符不得与紧邻引号串合并（--opt="v" 合并仅限带前缀）
(check (bash->sh-stem "[ \"$animal\" = \"cat\" ]")
  =>
  '([ (sh-ref "animal") "=" "cat" "]")
) ;check
(check (bash->sh-stem "test \"$x\" = 'a'") => '(test (sh-ref "x") "=" "a"))
;; test 的裸 "!=" 运算符同样不得与紧邻引号串合并（issue #236：
;; 误合并成 "!=b" 会使 test 报 extra argument 并以退出码 2 失败）
(check (bash->sh-stem "[ \"a\" != \"b\" ]") => '([ "a" "!=" "b" "]"))
(check (bash->sh-stem "test \"$x\" != 'y'") => '(test (sh-ref "x") "!=" "y"))

;; 空分支体是语法错误（issue #237，与 bash 一致）：then/else 后
;; 直接跟 ; 或块终止符必须报错，不得静默解析为空操作。

(define (parse-error-message text)
  (guard
    (e (#t (if (error-object? e) (error-object-message e) e)))
    (bash->sh-stem text)
    #f
  ) ;guard
) ;define

(check (parse-error-message "if true; then echo ok; else; fi")
  =>
  "expected command list after 'else'"
) ;check
(check (parse-error-message "if false; then echo a; else ; fi")
  =>
  "expected command list after 'else'"
) ;check
(check (parse-error-message "if true; then; fi")
  =>
  "expected command list after 'then'"
) ;check
(check (parse-error-message "if false; then echo a; elif true; then echo b; else; fi")
  =>
  "expected command list after 'else'"
) ;check
(check (parse-error-message "if false; then echo a; elif true; then; fi")
  =>
  "expected command list after 'then'"
) ;check
(check (parse-error-message "if true; then fi")
  =>
  "expected command list after 'then'"
) ;check
(check (parse-error-message "if true; then echo ok; else fi")
  =>
  "expected command list after 'else'"
) ;check
;; then/else 后紧跟换行的多行写法仍合法（bash 同样接受）
(check (bash->sh-stem "if true; then\necho ok\nelse\necho no\nfi")
  =>
  '(sh-if (true) (echo "ok") (echo "no"))
) ;check

(check-report)
