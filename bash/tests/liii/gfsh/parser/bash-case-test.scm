;; bash->sh-stem
;; 将 bash case 语法解析为 (sh-case word clause ...) 语法树。
;; 与 sh-while 同策略：解析阶段必须成功产出节点（否则 guard 会对含
;; case 的命令整条拦截）；gfsh 执行层不支持 case，在 sh-stem-eval 报错。
;;
;; 语法
;; ----
;; (bash->sh-stem text)
;;
;; 参数
;; ----
;; text : string?
;; 含 case 语法的 bash 命令行源码字符串。
;;
;; 返回值
;; -----
;; pair?
;; (sh-case word ((sh-list pat ...) body) ...) 节点；缺 'in'/'esac'/')'
;; 等语法错误抛异常，;& 与 ;;& 终止符抛 'value-error 提示不支持。

(import (scheme base)
  (scheme file)
  (scheme read)
  (liii check)
  (liii os)
  (liii gfsh parser)
) ;import

(check-set-mode! 'report-failed)

;; 4.15 case 语法识别
;; case 解析为 (sh-case word ((sh-list pat ...) body) ...)，与 sh-while
;; 同策略：执行层不支持会在 sh-stem-eval 时报错；但解析阶段必须
;; 成功，否则 guard 会对含 case 的命令整条拦截。
(check (bash->sh-stem "case $x in a) echo A ;; esac")
  =>
  '(sh-case (sh-ref "x") ((sh-list "a") (echo "A")))
) ;check
(check (bash->sh-stem "case $f in *.scm) echo scheme ;; *) echo other ;; esac")
  =>
  '(sh-case (sh-ref "f")
     ((sh-list "*.scm") (echo "scheme"))
     ((sh-list "*") (echo "other")))
) ;check
;; 多模式 | 与前导 ( 写法
(check (bash->sh-stem "case $x in a|b) echo AB ;; (c) echo C ;; esac")
  =>
  '(sh-case (sh-ref "x")
     ((sh-list "a" "b") (echo "AB"))
     ((sh-list "c") (echo "C")))
) ;check
;; glob 字符类与引号模式
(check (bash->sh-stem "case $a in [Yy]|[Yy][Ee][Ss]) echo yes ;; esac")
  =>
  '(sh-case (sh-ref "a") ((sh-list "[Yy]" "[Yy][Ee][Ss]") (echo "yes")))
) ;check
(check (bash->sh-stem "case $x in \"a b\") echo AB ;; 'c') echo C ;; esac")
  =>
  '(sh-case (sh-ref "x")
     ((sh-list "a b") (echo "AB"))
     ((sh-list "c") (echo "C")))
) ;check
;; 分支体多命令与空分支体
(check (bash->sh-stem "case $x in a) echo 1; echo 2 ;; b) : ;; esac")
  =>
  '(sh-case (sh-ref "x")
     ((sh-list "a") (sh-seq (echo "1") (echo "2")))
     ((sh-list "b") (:)))
) ;check
(check (bash->sh-stem "case $x in skip) ;; *) echo go ;; esac")
  =>
  '(sh-case (sh-ref "x") ((sh-list "skip") (noop)) ((sh-list "*") (echo "go")))
) ;check
;; 多行写法：换行分隔分支，末分支可省略 ;;
(check (bash->sh-stem "case $x in\n  a)\n    echo A\n    ;;\n  *) echo other ;;\nesac")
  =>
  '(sh-case (sh-ref "x")
     ((sh-list "a") (echo "A"))
     ((sh-list "*") (echo "other")))
) ;check
(check (bash->sh-stem "case $x in a) echo A esac")
  =>
  '(sh-case (sh-ref "x") ((sh-list "a") (echo "A")))
) ;check
;; 待匹配词可以是普通词或引号串；Bash 不对 case 主词做 pathname expansion
(check (bash->sh-stem "case *.log in \"*.log\") echo hit ;; esac")
  =>
  '(sh-case "*.log" ((sh-list "*.log") (echo "hit")))
) ;check
(check (bash->sh-stem "case $f in a) echo A ;; esac")
  =>
  '(sh-case (sh-ref "f") ((sh-list "a") (echo "A")))
) ;check
(check (bash->sh-stem "case hello in hello) echo hi ;; esac")
  =>
  '(sh-case "hello" ((sh-list "hello") (echo "hi")))
) ;check
(check (bash->sh-stem "case \"$x\" in a) echo A ;; esac")
  =>
  '(sh-case (sh-ref "x") ((sh-list "a") (echo "A")))
) ;check
;; case 与 && 组合：case 作为右侧操作数
(check (bash->sh-stem "echo start && case $x in a) echo A ;; esac")
  =>
  '(sh-and (echo "start") (sh-case (sh-ref "x") ((sh-list "a") (echo "A"))))
) ;check
;; 分支体内的 if / 重定向照常解析
(check (bash->sh-stem "case $x in a) if true; then echo A; fi ;; esac")
  =>
  '(sh-case (sh-ref "x") ((sh-list "a") (sh-if (true) (echo "A") (noop))))
) ;check
(check (bash->sh-stem "case $x in a) echo A > out.txt ;; esac")
  =>
  '(sh-case (sh-ref "x") ((sh-list "a") (sh-out "out.txt" (echo "A"))))
) ;check

;; 参数位的 case/esac 仍是普通词（保留字仅在命令位置生效）
(check (bash->sh-stem "echo case") => '(echo "case"))
(check (bash->sh-stem "echo esac") => '(echo "esac"))
(check (bash->sh-stem "grep case file.txt") => '(grep "case" "file.txt"))
(check (bash->sh-stem "type case") => '(type "case"))
(check (bash->sh-stem "type esac") => '(type "esac"))

;; case 语法错误：缺 'in' / 缺 'esac' / 缺 ')' / ;& 与 ;;& 不支持
(let ((msg
        (guard
          (e (#t (if (error-object? e) (error-object-message e) e)))
          (bash->sh-stem "case $x a) echo A ;; esac")
          #f
        ) ;guard
      ) ;msg
     ) ;
  (check msg => "expected 'in' after case word")
) ;let
(let ((msg
        (guard
          (e (#t (if (error-object? e) (error-object-message e) e)))
          (bash->sh-stem "case $x in a) echo A ;;")
          #f
        ) ;guard
      ) ;msg
     ) ;
  (check msg => "expected 'esac' in case expression")
) ;let
(let ((msg
        (guard
          (e (#t (if (error-object? e) (error-object-message e) e)))
          (bash->sh-stem "case $x in a echo A ;; esac")
          #f
        ) ;guard
      ) ;msg
     ) ;
  (check msg => "expected '|' or ')' after case pattern")
) ;let
(check-catch 'value-error
  (bash->sh-stem "case $x in a) echo A ;& b) echo B ;; esac")
) ;check-catch
(check-catch 'value-error
  (bash->sh-stem "case $x in a*) echo A ;;& *z) echo Z ;; esac")
) ;check-catch
(check-catch 'value-error (bash->sh-stem "case"))

(check-report)
