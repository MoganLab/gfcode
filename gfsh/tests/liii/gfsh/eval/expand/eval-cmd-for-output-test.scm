;; eval-cmd-for-output
;; 命令替换：求值命令并返回其标准输出（剔除尾部换行）。
;;
;; 语法
;; ----
;; (eval-cmd-for-output cmd ev)
;;
;; 参数
;; ----
;; cmd : list? 或 symbol?
;; 命令节点（简单命令或 command/sh-cmd 等节点）。
;; ev : procedure?
;; 内建命令与 command 查询模式回填的求值器（公开 sh-stem-eval，
;; 内含安全扫描，保证嵌套命令替换也过安全检查）。
;;
;; 返回值
;; -----
;; string?
;; 命令的标准输出文本，尾部换行被剔除，空格保留。

(import (scheme base)
  (liii check)
  (liii string)
  (liii gfsh parser)
  (liii gfsh eval)
  (liii gfsh eval expand)
  (liii gfsh state)
) ;import

(check-set-mode! 'report-failed)

;; 外部命令：echo 输出被捕获，尾部换行剔除
(check (eval-cmd-for-output '(echo "hello") sh-stem-eval) => "hello")

;; 多参数 echo 输出以空格连接
(check (eval-cmd-for-output '(echo "a" "b" "c") sh-stem-eval) => "a b c")

;; 内建命令经 ev 求值并捕获 stdout
(check (eval-cmd-for-output '(echo "x") sh-stem-eval) => "x")

;; 命令替换尾部空白（含 Windows \r\n）被剔除
(check (string-contains? (eval-cmd-for-output '(echo "line") sh-stem-eval) "\n")
  =>
  #f
) ;check

;; 参数个数错误
(check-catch 'wrong-number-of-args (eval-cmd-for-output '(echo "x")))
(check-catch 'wrong-number-of-args
  (eval-cmd-for-output '(echo "x") sh-stem-eval #f)
) ;check-catch

(check (eval-cmd-for-output '(sh-in (sh-heredoc "fix(compaction): 中文\n\n(%display-stderr summary)\n")
                               (cat))
         sh-stem-eval
       ) ;eval-cmd-for-output
  =>
  "fix(compaction): 中文\n\n(%display-stderr summary)"
) ;check

(define (expanded-args src)
  (expand-arg-list (cdr (bash->sh-stem src)) sh-stem-eval)
) ;define

(check (expanded-args "printf '%s' \"$(cat <<'EOF'\n  中文 ) ' \" $X $(echo literal)\n\n结尾  \n\nEOF\n)\" tail"
       ) ;expanded-args
  =>
  '("%s" "  中文 ) ' \" $X $(echo literal)\n\n结尾  " "tail")
) ;check

(sh-var-set! "GFSH_HD_VAR" "a b")
(check (expanded-args "printf \"$(cat <<END\n$GFSH_HD_VAR $(echo nested)\nEND\n)\"")
  =>
  '("a b nested")
) ;check
(check (expanded-args "printf \"$(printf '%s' \"$(cat <<'END'\n( inner\nEND\n)\")\"")
  =>
  '("( inner")
) ;check
(check (expanded-args "printf \"$(cat <<END\nEND\n)\" tail") => '("" "tail"))
(check (expanded-args "printf $(cat <<END\na b\nEND\n)") => '("a" "b"))

(check (expanded-args "printf \"$(cat <<END\n\\$GFSH_HD_VAR $GFSH_HD_VAR\nEND\n)\"")
  =>
  '("$GFSH_HD_VAR a b")
) ;check

(check-report)
