;; sh-check-safety!
;; 检查 AST 安全性，凡出现 rm 命令直接中断并拒绝执行。
;;
;; 语法
;; ----
;; (sh-check-safety! ast)
;;
;; 参数
;; ----
;; ast : any?
;; 待执行的 sh-stem AST。
;;
;; 返回值
;; -----
;; boolean?
;; 安全通过返回 #t；若包含 rm 命令则抛出错误。

(import (scheme base) (liii check) (liii gfsh state))

(check-set-mode! 'report-failed)

;; 正常命令安全通过
(check-true (sh-check-safety! '(git "status")))
(check-true (sh-check-safety! '(sh-and (mkdir "test") (cd "test"))))
(check-true (sh-check-safety! '(sh-pipe (ls) (grep "scm"))))

;; 针对 rm 命令的严格拦截测试（无论是顶层、组合子、管道还是子shell）
(check-catch 'security-error (sh-check-safety! '(rm "foo.txt")))
(check-catch 'security-error (sh-check-safety! '(rm "-rf" "/tmp/test")))
(check-catch 'security-error
  (sh-check-safety! '(sh-and (mkdir "d") (rm "-rf" "d")))
) ;check-catch
(check-catch 'security-error (sh-check-safety! '(sh-pipe (ls) (rm "a"))))
(check-catch 'security-error (sh-check-safety! '(gf "sh" (rm "f"))))
(check-catch 'security-error
  (sh-check-safety! '(sh-for "x" (sh-list "1" "2") (rm (sh-ref "x"))))
) ;check-catch

;; 命令名规范化：Windows 可执行后缀、大小写、路径前缀不得绕过拦截
(check-catch 'security-error (sh-check-safety! '(rm.exe "foo.txt")))
(check-catch 'security-error (sh-check-safety! '(RM "foo.txt")))
(check-catch 'security-error (sh-check-safety! '("RM.EXE" "foo.txt")))
(check-catch 'security-error
  (sh-check-safety! '("C:\\usr\\bin\\rm.exe" "foo.txt"))
) ;check-catch
(check-catch 'security-error (sh-check-safety! '("/usr/bin/rm" "foo.txt")))
(check-catch 'security-error (sh-check-safety! '("./rm.cmd" "foo.txt")))

;; 规范化不应误拦：名字仅含 rm 子串或 rm 作为参数/变量名时放行
(check-true (sh-check-safety! '(rmdir "d")))
(check-true (sh-check-safety! '(echo "rm")))
(check-true (sh-check-safety! '(echo (sh-ref "rm"))))
(check-true (sh-check-safety! '(sh-set "rm" "value")))

(check-report)
