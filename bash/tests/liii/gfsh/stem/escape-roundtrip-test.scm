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
  '("echo \\$TMP"
    "echo a\\$b"
    "echo \"x\\$y\""
    "echo \\$(echo hi)"
    "echo \\${TMP}"
    "echo \"\\${TMP}\""
    "echo \\~"
    "echo \\\\$TMP"
    "echo \\$A-$B"
    "FOO=\\$x"
    "export A=\\$TMP"
    "FOO=$BAR"
    "FOO=\"$BAR/x\""
    "FOO=\\$x cmd")
) ;for-each

;; 生成文本层面：字面 $ 必须被引号/反斜杠保护
(check (sh-stem->bash '(echo "$TMP")) => "echo \"\\$TMP\"")
(check (sh-stem->bash '(echo "a$b")) => "echo \"a\\$b\"")
(check (sh-stem->bash '(echo "$(echo hi)")) => "echo \"\\$(echo hi)\"")
(check (sh-stem->bash '(sh-set "FOO" "$x")) => "export FOO=\"\\$x\"")
;; 展开节点值保持裸形式（仍要展开），不被误引号抑制
(check (sh-stem->bash '(sh-set "FOO" (sh-ref "BAR"))) => "export FOO=$BAR")
(check (sh-stem->bash '(sh-set "FOO" (sh-concat (sh-ref "BAR") "/x")))
  =>
  "export FOO=$BAR/x"
) ;check
;; env 前缀赋值的节点值同样只引值部分
(check (sh-stem->bash '(env (sh-concat "FOO" "=" (sh-ref "BAR")) "cmd"))
  =>
  "FOO=$BAR cmd"
) ;check
(check (sh-stem->bash '(env "FOO=$x" "cmd")) => "FOO=\"\\$x\" cmd")

(check-report)
