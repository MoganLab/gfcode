;; sh-stem->bash 转义往返
;; 含 \$ 转义的命令经 bash->sh-stem → sh-stem->bash 往返后语义不变
;; （issue #242）：字面 $ 必须重新加引号/转义，不得裸奔触发二次展开。
;;
;; 语法
;; ----
;; (sh-stem->bash node)
;;
;; 参数
;; ----
;; node : pair?
;; sh-stem 节点（这里用 bash->sh-stem 从含转义的文本生成）。
;;
;; 返回值
;; -----
;; string?
;; bash 文本；再次 bash->sh-stem 解析得到与原 AST 等价的结构
;; （字面串仍是字面串，展开节点仍是展开节点）。

(import (scheme base) (liii check) (liii gfsh parser) (liii gfsh stem))

(check-set-mode! 'report-failed)

;; 往返后 AST 等价：字面 $ 不变成 sh-ref
(for-each
  (lambda (text)
    (let ((ast (bash->sh-stem text)))
      (check (bash->sh-stem (sh-stem->bash ast)) => ast)
    ) ;let
  ) ;lambda
  '("echo \\$TMP" "echo a\\$b" "echo \"x\\$y\"" "echo \\$(echo hi)"
    "echo \\${TMP}" "echo \"\\${TMP}\"" "echo \\~" "echo \\\\$TMP"
    "echo \\$A-$B" "FOO=\\$x" "export A=\\$TMP" "FOO=$BAR" "FOO=\"$BAR/x\""
    "FOO=\\$x cmd")
) ;for-each

;; 生成文本层面：字面 $ 必须被引号/反斜杠保护
(check (sh-stem->bash '(echo "$TMP")) => "echo \"\\$TMP\"")
(check (sh-stem->bash '(echo "a$b")) => "echo \"a\\$b\"")
(check (sh-stem->bash '(echo "$(echo hi)")) => "echo \"\\$(echo hi)\"")
(check (sh-stem->bash '(sh-set "FOO" "$x")) => "export FOO=\"\\$x\"")
;; 展开节点值保持裸形式（仍要展开），不被误引号抑制
(check (sh-stem->bash '(sh-set "FOO" (sh-ref "BAR"))) => "export FOO=$BAR")
(check
  (sh-stem->bash '(sh-set "FOO" (sh-concat (sh-ref "BAR") "/x")))
  =>
  "export FOO=$BAR/x"
) ;check
;; env 前缀赋值的节点值同样只引值部分
(check
  (sh-stem->bash '(env (sh-concat "FOO" "=" (sh-ref "BAR")) "cmd"))
  =>
  "FOO=$BAR cmd"
) ;check
(check (sh-stem->bash '(env "FOO=$x" "cmd")) => "FOO=\"\\$x\" cmd")

;; 复合词中变量引用与字面量相邻：必须加花括号，
;; 否则 echo "$X"suffix 会还原成 $Xsuffix 并在二次解析时变量名变长
(check
  (sh-stem->bash '(echo (sh-concat (sh-ref "X") "suffix")))
  =>
  "echo ${X}suffix"
) ;check
(check
  (sh-stem->bash '(echo (sh-concat (sh-ref "X") "suf" (sh-ref "Y") "end")))
  =>
  "echo ${X}suf${Y}end"
) ;check
(check
  (sh-stem->bash '(sh-set "B" (sh-concat "pre" (sh-ref "X") "end")))
  =>
  "export B=pre${X}end"
) ;check
(for-each
  (lambda (src)
    (let* ((ast (bash->sh-stem src)) (text (sh-stem->bash ast)))
      (check text => src)
      (check (bash->sh-stem text) => ast)
    ) ;let*
  ) ;lambda
  '("echo ${prefix}file*.txt" "echo ${prefix}_?.log" "echo $prefix*.txt")
) ;for-each

;; 相邻均为变量引用（$X$Y）不加花括号，往返不变
(check
  (sh-stem->bash '(echo (sh-concat (sh-ref "X") (sh-ref "Y"))))
  =>
  "echo $X$Y"
) ;check
(check (sh-stem->bash '(echo (sh-ref "HOME"))) => "echo $HOME")
;; $? 不加花括号（单字符名且 next 为空）
(check
  (sh-stem->bash '(echo (sh-concat "code=" (sh-ref "?"))))
  =>
  "echo code=$?"
) ;check

;; 赋值值中的字面 glob 哨兵也必须归一化为普通字符
(check (bash->sh-stem "X=\\*.log") => '(sh-set "X" "*.log"))
(check (bash->sh-stem "X=\"*.log\"") => '(sh-set "X" "*.log"))
(check (bash->sh-stem "X=\"$Y*.log\" cmd")
  =>
  '(env (sh-concat "X" "=" (sh-concat (sh-ref "Y") "*.log")) "cmd")
) ;check
(let* ((ast (bash->sh-stem "X=\"$Y*.log\" cmd"))
       (assignment (cadr ast))
       (value (cadddr assignment))
      ) ;
  (check value => (list 'sh-concat (list 'sh-ref "Y") "*.log"))
) ;let*
(for-each
  (lambda (text)
    (let ((ast (bash->sh-stem text)))
      (check (bash->sh-stem (sh-stem->bash ast)) => ast)
    ) ;let
  ) ;lambda
  '("X=\\*.log" "X=\"*.log\"")
) ;for-each

;; 复合词往返：bash->sh-stem -> sh-stem->bash -> bash->sh-stem 语义不变
(for-each
  (lambda (text)
    (let ((ast (bash->sh-stem text)))
      (check (bash->sh-stem (sh-stem->bash ast)) => ast)
    ) ;let
  ) ;lambda
  '("echo --pretty=format:'%h %s' HEAD" "echo \"$X\"suffix \"$X\"suf\"$Y\"end"
    "echo pre'$X'\"$Y\"suffix\\$Z" "A=x'y'z echo ok"
    "export A='~'/x B=pre\"$X\"end" "echo $X$Y \"$X\"suffix")
) ;for-each

(check-report)
