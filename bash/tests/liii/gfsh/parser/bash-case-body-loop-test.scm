;; bash->sh-stem
;; case 分支体首词为保留字（then/elif/else/fi/do/done）曾导致死循环：
;; parse-simple-or-env 在 words 为空时把这些保留字当停止符原样返回 noop
;; 且不消费该 token，parse-and-or 返回未前进的 rem，parse-case-body-inner
;; 的 else 分支反复以同一 cur 循环。bash 同样视其为分支体内语法错误，
;; 故应抛 value-error 而非挂死。
;;
;; 语法
;; ----
;; (bash->sh-stem text)
;;
;; 参数
;; ----
;; text : string?
;;
;; 返回值
;; -----
;; pair?；分支体首词为保留字时抛 value-error。

(import (scheme base) (liii check) (liii gfsh parser))

(check-set-mode! 'report-failed)

;; 复现死循环的原始输入（修复前挂死，修复后抛 value-error）
(check-catch 'value-error (bash->sh-stem "case x in a) then"))
(check-catch 'value-error (bash->sh-stem "case x in a) fi"))
(check-catch 'value-error (bash->sh-stem "case x in a) do"))
(check-catch 'value-error (bash->sh-stem "case x in a) else"))
(check-catch 'value-error
  (bash->sh-stem "case x in a) elif y in b) echo c;; esac")
) ;check-catch
(check-catch 'value-error (bash->sh-stem "case x in a) done"))

;; 正常 case 仍可解析（回归保护）
(check (bash->sh-stem "case x in a) echo b;; esac")
  =>
  '(sh-case "x" ((sh-list "a") (echo "b")))
) ;check

(check-report)
