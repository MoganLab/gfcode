;; bash->sh-stem
;; 将 bash while 循环解析为 sh-while 语法树：(sh-while cond body)，
;; 执行层不支持会在 sh-stem-eval 报错；解析阶段必须成功，否则 guard 会对
;; 含 while 的命令整条拦截。缺少 'do'/'done' 抛可读 value-error。
;;
;; 语法
;; ----
;; (bash->sh-stem text)
;;
;; 参数
;; ----
;; text : string?
;; 含 while 语法的 bash 命令行源码字符串。
;;
;; 返回值
;; -----
;; pair?
;; (sh-while cond body) 节点；while 作为命令参数时按普通词解析。

(import (scheme base) (liii check) (liii gfsh parser))

(check-set-mode! 'report-failed)

;; while 解析为 (sh-while cond body)
(check (bash->sh-stem "while true; do echo 1; done")
  =>
  '(sh-while (true) (echo "1"))
) ;check
(check (bash->sh-stem "while [ $i -lt 10 ]; do echo $i; done")
  =>
  '(sh-while ([ (sh-ref "i") "-lt" "10" "]") (echo (sh-ref "i")))
) ;check
(check (bash->sh-stem "while read line; do echo $line; done")
  =>
  '(sh-while (read "line") (echo (sh-ref "line")))
) ;check
;; while 与 && 组合：while 作为右侧操作数，解析为 sh-while 节点
(check (bash->sh-stem "echo start && while true; do echo 1; done")
  =>
  '(sh-and (echo "start") (sh-while (true) (echo "1")))
) ;check

;; 缺少 'do' / 'done' 仍是语法错误（解析阶段报错）。
;; 注意 (error "msg") 形式的 error-id 是消息本身，用 guard 取消息验证。
(let ((msg
        (guard
          (e (#t (if (error-object? e) (error-object-message e) e)))
          (bash->sh-stem "while true")
          #f
        ) ;guard
      ) ;msg
     ) ;
  (check msg => "expected 'do' after while condition")
) ;let
(let ((msg
        (guard
          (e (#t (if (error-object? e) (error-object-message e) e)))
          (bash->sh-stem "while true; do echo 1")
          #f
        ) ;guard
      ) ;msg
     ) ;
  (check msg => "expected 'done' in while loop")
) ;let

;; while 作为命令参数时按普通词解析
(check (bash->sh-stem "echo while") => '(echo "while"))
(check (bash->sh-stem "grep while file.txt") => '(grep "while" "file.txt"))

(check-report)
