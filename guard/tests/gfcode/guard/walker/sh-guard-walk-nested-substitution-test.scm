;; sh-guard-walk-nested-substitution
;; 深度嵌套命令替换的单次遍历回归：每层词此前被遍历两次（static-word 与
;; walk-word），导致深嵌命令替换呈指数级开销（深 18 约 18s，可被小 payload
;; 拖垮 guard）。改为每个词只遍历一次，同时收集静态值与嵌套调用。
;;
;; 语法
;; ----
;; (sh-guard-walk ast (cwd "."))
;;
;; 参数
;; ----
;; ast : pair?
;; bash->sh-stem 产生的 sh-stem。
;;
;; cwd : string?
;; 可选工作目录，用于解析相对写目标与 cd 跟踪；缺省 "."。
;;
;; 返回值
;; ----
;; list?
;; 每层嵌套命令替换产生一条 invocation；深度 N 的 echo $(echo $(... $(echo deep) ...))
;; 应返回 N+1 条调用（最内层 echo deep 到最外层 echo）。

(import (scheme base) (liii check) (liii gfsh parser) (gfcode guard walker))
(check-set-mode! 'report-failed)

(define (build-nested depth)
  (let loop
    ((n depth) (acc "deep"))
    (if (= n 0)
      (string-append "echo " acc)
      (loop (- n 1) (string-append "$(echo " acc ")"))
    ) ;if
  ) ;let
) ;define

;; 深度 15：此前每层词二次遍历导致指数级开销（约 2^15 量级），单次遍历后
;; 应在可接受时间内完成。断言调用数 = 深度 + 1（每层一个 echo）。
(let ((calls (sh-guard-walk (bash->sh-stem (build-nested 15)) "/ws")))
  (check (length calls) => 16)
) ;let

;; 深度 20 同样应快速完成且调用数正确。
(let ((calls (sh-guard-walk (bash->sh-stem (build-nested 20)) "/ws")))
  (check (length calls) => 21)
) ;let

;; 最内层 echo deep 的命令名仍被正确分析。
(let ((calls (sh-guard-walk (bash->sh-stem (build-nested 3)) "/ws")))
  (check (length calls) => 4)
  (check (cdr (assq 'command (list-ref calls 3))) => "echo")
) ;let

(check-report)
