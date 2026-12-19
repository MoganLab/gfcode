;; bash->sh-stem
;; $() 命令替换内的括号配对：引号内、转义的括号不参与配对（bash 语义）。
;;
;; 语法
;; ----
;; (bash->sh-stem text)
;;
;; 参数
;; ----
;; text : string?
;; bash 命令行源码字符串。
;;
;; 返回值
;; -----
;; pair?
;; 解析生成的 sh-stem 结构节点。$() 未闭合（引号外裸括号计深后
;; 无法配平）时报 value-error。

(import (scheme base) (liii check) (liii gfsh parser))

(check-set-mode! 'report-failed)

;; 双引号内的 ( 不计配对深度：grep "define (foo" 这类模式
;; 曾导致外层 $() 误判未闭合（guard 分析 fail-closed）
(check (bash->sh-stem "echo $(grep \"define (foo\" x)")
  =>
  '(echo (sh-cmd (grep "define (foo" "x")))
) ;check
(check (bash->sh-stem "echo $(grep \"(foo\" x)")
  =>
  '(echo (sh-cmd (grep "(foo" "x")))
) ;check
;; 双引号内的 ) 也不提前闭合外层 $()
(check (bash->sh-stem "echo $(grep \")foo\" x)")
  =>
  '(echo (sh-cmd (grep ")foo" "x")))
) ;check
;; 单引号内的 ( 同样不参与配对
(check (bash->sh-stem "echo $(echo 'a(b')") => '(echo (sh-cmd (echo "a(b"))))
;; 双引号内嵌套 $()：内部按完整 shell 语法递归配对
(check (bash->sh-stem "echo \"$(grep \"(x\" f)\"")
  =>
  '(echo (sh-concat (sh-cmd (grep "(x" "f"))))
) ;check
;; \) 转义的 ) 不闭合外层 $()
(check (bash->sh-stem "echo $(echo a\\)b)") => '(echo (sh-cmd (echo "a)b"))))
;; 引号外裸 ( 仍计深（bash 同样报未闭合），不得静默吞掉
(check-catch 'value-error (bash->sh-stem "echo $(echo a(b)"))
;; 真正未闭合的 $() 仍报错
(check-catch 'value-error (bash->sh-stem "echo $(echo a"))
;; 闭合 ')' 恰在文本末尾：不得误判未闭合（len 边界回归）
(check (bash->sh-stem "echo $(echo a;b)")
  =>
  '(echo (sh-cmd (sh-seq (echo "a") (b))))
) ;check
(check (bash->sh-stem "$(date)") => '((sh-cmd (date))))
;; 嵌套 $() 与引号混用：内外层的引号括号互不干扰
(check (bash->sh-stem "echo $(echo $(grep \"(\" f))")
  =>
  '(echo (sh-cmd (echo (sh-cmd (grep "(" "f")))))
) ;check

(check (bash->sh-stem "printf '%s' \"$(cat <<'EOF'\nfix(compaction): 中文\n\n(%display-stderr summary)\nEOF\n)\""
       ) ;bash->sh-stem
  =>
  '(printf "%s"
     (sh-concat (sh-cmd (sh-in (sh-heredoc "fix(compaction): 中文\n\n(%display-stderr summary)\n")
                          (cat)))))
) ;check

(check-catch 'value-error (bash->sh-stem "echo $(cat <<'END'\n)\n)"))
(check (bash->sh-stem "echo $(cat <<< 'x')")
  =>
  '(echo (sh-cmd (sh-in (sh-heredoc "x\n") (cat))))
) ;check

(check-report)
