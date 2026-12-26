;; 反斜杠转义的展开层行为
;; \$ 转义产生的字面 $ 不触发变量/命令替换展开（issue #242）。
;;
;; 语法
;; ----
;; 经 (sh-stem-eval (bash->sh-stem text)) 求值含 \$ / \~ 的 bash 文本。
;;
;; 参数
;; ----
;; text : string?
;; 含转义的 bash 命令文本。
;;
;; 返回值
;; -----
;; 退出码 0；echo 输出字面形式（不展开、未绑定变量不报错）。
;; \$VAR / a\$b / "\$x" / \$(cmd) / \${x} 均输出字面 $ 文本；
;; 未转义的 $VAR 仍正常展开。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii string)
  (liii path)
  (liii tempfile)
  (liii gfsh parser)
  (liii gfsh eval)
  (liii gfsh state)
) ;import

(check-set-mode! 'report-failed)

(define (echo-output text)
  (with-output-to-string (lambda () (sh-stem-eval (bash->sh-stem text))))
) ;define

;; \$VAR：不展开，输出字面 "$VAR"（即使变量已绑定）
(sh-var-set! "GFSH_ESC_VAR" "bound-value")
(check (echo-output "echo \\$GFSH_ESC_VAR") => "$GFSH_ESC_VAR\n")
;; 未绑定变量不报错：a\$b 输出 a$b
(check (echo-output "echo a\\$GFSH_ESC_UNBOUND") => "a$GFSH_ESC_UNBOUND\n")
;; 双引号内 \$ 同样保留字面 $
(check (echo-output "echo \"x\\$GFSH_ESC_UNBOUND\"") => "x$GFSH_ESC_UNBOUND\n")
;; \$(cmd)：不执行子 shell，输出字面 $(cmd)
(check (echo-output "echo \\$(echo hi)") => "$(echo hi)\n")
;; \${x}：输出字面 ${x}（设计保证而非跳读巧合）
(check (echo-output "echo \\${GFSH_ESC_VAR}") => "${GFSH_ESC_VAR}\n")
(check (echo-output "echo \"\\${GFSH_ESC_VAR}\"") => "${GFSH_ESC_VAR}\n")
;; \~ 不展开为 home
(check (echo-output "echo \\~") => "~\n")
;; \\$VAR：字面反斜杠 + 正常展开（与 bash 一致）
(check (echo-output "echo \\\\$GFSH_ESC_VAR")
  =>
  (string-append "\\bound-value\n")
) ;check
;; 未转义的 $VAR 不受影响
(check (echo-output "echo $GFSH_ESC_VAR") => "bound-value\n")
;; 转义与展开混排
(check (echo-output "echo \\$A-$GFSH_ESC_VAR") => "$A-bound-value\n")

;; 赋值：FOO=\$x 存字面 "$x"，后续 "$FOO" 不再二次展开
(check (sh-stem-eval (bash->sh-stem "GFSH_ESC_A=\\$GFSH_ESC_VAR")) => 0)
(check (sh-var-ref "GFSH_ESC_A") => "$GFSH_ESC_VAR")
(check (echo-output "echo \"$GFSH_ESC_A\"") => "$GFSH_ESC_VAR\n")
;; FOO=$BAR 仍先展开再赋值
(check (sh-stem-eval (bash->sh-stem "GFSH_ESC_B=$GFSH_ESC_VAR")) => 0)
(check (sh-var-ref "GFSH_ESC_B") => "bound-value")
;; export 同样生效
(check (sh-stem-eval (bash->sh-stem "export GFSH_ESC_C=\\$x")) => 0)
(check (sh-var-ref "GFSH_ESC_C") => "$x")

;; 字面 glob 元字符存入赋值时不得泄漏内部哨兵
(sh-var-set! "GFSH_ESC_GLOB_SUFFIX" "suffix")
(check (sh-stem-eval (bash->sh-stem "GFSH_ESC_GLOB_A=\\*.log")) => 0)
(check (sh-var-ref "GFSH_ESC_GLOB_A") => "*.log")
(check (sh-stem-eval (bash->sh-stem "export GFSH_ESC_GLOB_B=\"*.log\"")) => 0)
(check (sh-var-ref "GFSH_ESC_GLOB_B") => "*.log")
(check (sh-stem-eval (bash->sh-stem "GFSH_ESC_GLOB_C=\"$GFSH_ESC_GLOB_SUFFIX*.log\""))
  =>
  0
) ;check
(check (sh-var-ref "GFSH_ESC_GLOB_C") => "suffix*.log")
(check (echo-output "GFSH_ESC_GLOB_D=\"*.log\" echo ok") => "ok\n")
(check (echo-output "GFSH_ESC_GLOB_E=\"$GFSH_ESC_GLOB_SUFFIX*.log\" echo ok")
  =>
  "ok\n"
) ;check

;; 重定向目标中的 \$ 同样是字面字符（不展开）：落盘文件名含 $
(with-temp-dir
  (lambda (dir)
    (let ((bash-dir (string-replace dir "\\" "/"))
          (target (path->string (path-join dir "gfsh_esc_$out.txt")))
         ) ;
      (check (sh-stem-eval (bash->sh-stem (string-append "echo hi > \"" bash-dir "/gfsh_esc_\\$out.txt\""))
             ) ;sh-stem-eval
        =>
        0
      ) ;check
      (check (file-exists? target) => #t)
    ) ;let
  ) ;lambda
) ;with-temp-dir

(check-report)
