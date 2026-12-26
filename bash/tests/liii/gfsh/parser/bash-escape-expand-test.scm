;; bash->sh-stem 反斜杠转义与展开
;; \$ 转义产生的字面 $ 不得进入展开节点（issue #242）。
;;
;; 语法
;; ----
;; (bash->sh-stem text)
;;
;; 参数
;; ----
;; text : string?
;; 含 \$ / \~ 转义的 bash 命令文本。
;;
;; 返回值
;; -----
;; pair?
;; sh-stem 节点：转义产生的 $ / ~ 归入字面串（相邻字面串合并），
;; 不产出 sh-ref / sh-cmd / sh-tilde；未转义的 $VAR 仍是 sh-ref。

(import (scheme base) (liii check) (liii gfsh parser))

(check-set-mode! 'report-failed)

;; \$VAR：整体是字面串 "$VAR"，不展开、不产生 sh-ref
(check (bash->sh-stem "echo \\$TMP") => '(echo "$TMP"))
(check (bash->sh-stem "echo a\\$b") => '(echo "a$b"))
(check (bash->sh-stem "echo \\$TMP/x") => '(echo "$TMP/x"))
;; 双引号内 \$ 同样保留字面 $
(check (bash->sh-stem "echo \"x\\$y\"") => '(echo "x$y"))
(check (bash->sh-stem "echo \"\\$TMP\"") => '(echo "$TMP"))
;; 词尾裸 \$（转义后无变量名）
(check (bash->sh-stem "echo a\\$") => '(echo "a$"))
(check (bash->sh-stem "echo \\$") => '(echo "$"))

;; \$(cmd)：不执行子 shell，整体字面量
(check (bash->sh-stem "echo \\$(echo hi)") => '(echo "$(echo hi)"))
;; \${x}：不触发 braced 展开，整体字面量
(check (bash->sh-stem "echo \\${TMP}") => '(echo "${TMP}"))
(check (bash->sh-stem "echo \"\\${TMP}\"") => '(echo "${TMP}"))
;; 嵌套括号的 \$(...) 同样整体字面量化
(check (bash->sh-stem "echo \\$(echo $(date))") => '(echo "$(echo $(date))"))

(check (bash->sh-stem "echo \\*{x") => '(echo "*{x"))
(check (bash->sh-stem "echo \\?{$USER}")
  =>
  '(echo (sh-concat "?" "{" (sh-ref "USER") "}"))
) ;check
(check (bash->sh-stem "echo \\[{x \\]{y") => '(echo "[{x" "]{y"))

;; \~ 不触发波浪号展开
(check (bash->sh-stem "echo \\~") => '(echo "~"))
(check (bash->sh-stem "cd \\~/git") => '(cd "~/git"))
;; \\~：反斜杠字面量 + 裸 ~（词中 ~ 本就不展开）
(check (bash->sh-stem "echo \\\\~") => '(echo "\\~"))

;; \\$VAR：第一个 \ 转义第二个 \，$VAR 仍展开（与 bash 一致）
(check (bash->sh-stem "echo \\\\$TMP")
  =>
  '(echo (sh-concat "\\" (sh-ref "TMP")))
) ;check
;; 未转义的 $VAR 不受影响
(check (bash->sh-stem "echo $TMP") => '(echo (sh-ref "TMP")))
(check (bash->sh-stem "echo $(date)") => '(echo (sh-cmd (date))))
;; 转义与展开混排：\$A 字面、$B 展开
(check (bash->sh-stem "echo \\$A-$B") => '(echo (sh-concat "$A-" (sh-ref "B"))))

;; 赋值：FOO=\$x 存字面 "$x"；FOO=$BAR 存展开节点（值先展开再赋值）
(check (bash->sh-stem "FOO=\\$x") => '(sh-set "FOO" "$x"))
(check (bash->sh-stem "export A=\\$TMP") => '(sh-set "A" "$TMP"))
(check (bash->sh-stem "FOO=$BAR") => '(sh-set "FOO" (sh-ref "BAR")))
(check (bash->sh-stem "FOO=\"a\\$b\"") => '(sh-set "FOO" "a$b"))
(check (bash->sh-stem "FOO=$BAR cmd")
  =>
  '(env (sh-concat "FOO" "=" (sh-ref "BAR")) "cmd")
) ;check
(check (bash->sh-stem "FOO=\\$x cmd") => '(env "FOO=$x" "cmd"))

;; 单引号内的原生控制字符（哨兵同形）还原为字面量，不触发展开
(check (bash->sh-stem "echo '\x01;TMP'") => '(echo "$TMP"))

(check-report)
