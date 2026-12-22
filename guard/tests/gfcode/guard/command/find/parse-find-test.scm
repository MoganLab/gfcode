;; parse-find
;; 静态解析 find 的搜索起点、链接模式、删除/文件输出动作和执行动作。
;;
;; 语法
;; ----
;; (parse-find argv)
;;
;; 参数
;; ----
;; argv : list?
;; 已静态展开的参数列表，动态参数以 #f 占位。
;;
;; 返回值
;; ----
;; 关联列表
;; 包含 link-mode（'P/'H/'L）、starts（搜索起点，缺省为 "."）、delete?、
;; outputs（输出文件参数列表）与 execs（执行动作列表）。
;; 内嵌 -exec/-execdir/-ok/-okdir 缺失终止符或 + 形式不合法时抛 sh-guard-analysis-error。

(import (scheme base) (liii check) (gfcode guard command find))
(check-set-mode! 'report-failed)

(define (ref p key)
  (cdr (assq key p))
) ;define

(check (ref (parse-find '()) 'starts) => '("."))
(check (ref (parse-find '()) 'link-mode) => 'P)
(check (ref (parse-find '()) 'delete?) => #f)

(check (ref (parse-find '("." "-name" "*.scm")) 'starts) => '("."))

(let ((p (parse-find '("-L" "src" "lib" "-type" "f"))))
  (check (ref p 'link-mode) => 'L)
  (check (ref p 'starts) => '("src" "lib"))
) ;let

(check (ref (parse-find '("-H" "-P" "src")) 'link-mode) => 'P)
(check (ref (parse-find '("-follow" "src")) 'link-mode) => 'L)
(check (ref (parse-find '("-O2" "-D" "tree" "src")) 'starts) => '("src"))

;; 首个表达式标记后不再视为搜索起点。
(check (ref (parse-find '("src" "-name" "foo")) 'starts) => '("src"))
(check (ref (parse-find '("(" "-name" "foo" ")")) 'starts) => '("."))

;; 选项参数中的 -delete 字符串只是模式，不能当成删除动作。
(let ((p (parse-find '("." "-name" "-delete"))))
  (check (ref p 'delete?) => #f)
) ;let

(let ((p (parse-find '("-name" "-delete" "-delete"))))
  (check (ref p 'starts) => '("."))
  (check (ref p 'delete?) => #t)
) ;let

(let ((p (parse-find '("a" "-fprint" "out1" "-fprint0" "out2" "-fls" "out3"
                       "-fprintf" "out4" "%p\n")
         ) ;parse-find
      ) ;p
     ) ;
  (check (ref p 'outputs) => '("out1" "out2" "out3" "out4"))
) ;let

;; 缺参数的 -fprint 记为动态输出以 fail-closed。
(check (ref (parse-find '("." "-fprint")) 'outputs) => '(#f))

;; -exec 到 ; 或末尾独立的 + 终止，后续表达式继续解析。
(let ((p (parse-find '("." "-exec" "rm" "{}" ";" "-delete"))))
  (check (ref p 'delete?) => #t)
  (check (length (ref p 'execs)) => 1)
  (check
    (car (cadr (list-ref (ref p 'execs) 0)))
    =>
    "rm"
  ) ;check
) ;let

(let ((p (parse-find '("." "-exec" "rm" "{}" "+" "-print"))))
  (check (length (ref p 'execs)) => 1)
) ;let

(check-catch 'sh-guard-analysis-error (parse-find '("." "-exec" "rm" "{}")))
(check-catch 'sh-guard-analysis-error (parse-find '("." "-exec" "rm" "+")))
(check-catch 'sh-guard-analysis-error (parse-find '("." "-exec")))

;; 表达式位置出现动态词无法静态判断动作，fail-closed。
(check (ref (parse-find '(#f)) 'starts) => '(#f))
(check-catch 'sh-guard-analysis-error (parse-find '("." "(" #f ")")))

(check-report)
