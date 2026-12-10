;; $? 特殊参数
;; 反映上一条已执行命令的退出码（bash 特殊参数 $?）。
;;
;; 语法
;; ----
;; 在 bash 文本中以 $? 引用，解析为 (sh-ref "?")，
;; 求值时取全局「上一条命令退出码」（sh-last-status）。
;;
;; 参数
;; ----
;; 无（特殊参数，单字符名 "?"）。
;;
;; 返回值
;; -----
;; string?
;; 上一条命令退出码的十进制字符串形式（已 mod 256 归一化）。

(import (scheme base)
  (liii check)
  (liii gfsh parser)
  (liii gfsh eval)
  (liii gfsh state)
) ;import
(check-set-mode! 'report-failed)

;; 基础：true/false 后 $? 反映其退出码，echo 自身退出码 0，
;; 且 echo 执行后 $? 被重置为 0（echo 成功）。
(sh-set-last-status! 0)
(check (sh-stem-eval (bash->sh-stem "true; echo $?")) => 0)
(check (sh-last-status) => 0)
(check (sh-stem-eval (bash->sh-stem "false; echo $?")) => 0)
(check (sh-last-status) => 0)

;; 输出内容：false 后 echo $? 打印 "1"
(sh-set-last-status! 0)
(check
  (with-output-to-string (lambda () (sh-stem-eval (bash->sh-stem "false; echo $?")))
  ) ;with-output-to-string
  =>
  "1\n"
) ;check
;; echo 成功后 $? 归 0，再次 echo $? 打印 "0"
(check
  (with-output-to-string (lambda () (sh-stem-eval (bash->sh-stem "false; echo $?; echo $?")))
  ) ;with-output-to-string
  =>
  "1\n0\n"
) ;check

;; 拼接展开：$? 与字面量混排
(sh-set-last-status! 3)
(check
  (with-output-to-string (lambda () (sh-stem-eval (bash->sh-stem "echo code=$?")))
  ) ;with-output-to-string
  =>
  "code=3\n"
) ;check

;; 赋值后 $? 为 0
(sh-set-last-status! 5)
(check (sh-stem-eval (bash->sh-stem "x=5; echo $?")) => 0)
(check
  (with-output-to-string (lambda () (sh-stem-eval (bash->sh-stem "x=5; echo $?")))
  ) ;with-output-to-string
  =>
  "0\n"
) ;check

;; && / || 短路后 $? 取最后执行的命令退出码
(check (sh-stem-eval (bash->sh-stem "true && false; echo $?")) => 0)
(check
  (with-output-to-string (lambda () (sh-stem-eval (bash->sh-stem "true && false; echo $?")))
  ) ;with-output-to-string
  =>
  "1\n"
) ;check
(check (sh-stem-eval (bash->sh-stem "false || true; echo $?")) => 0)

;; ! 取反后 $? 为 0/1
(check (sh-stem-eval (bash->sh-stem "! false; echo $?")) => 0)
(check (sh-stem-eval (bash->sh-stem "! true; echo $?")) => 0)

;; if 取最终执行分支退出码；条件为 false 走 else 分支
(check (sh-stem-eval (bash->sh-stem "if false; then echo a; fi; echo $?")) => 0)
(check (sh-stem-eval (bash->sh-stem "if false; then true; else false; fi; echo $?"))
  =>
  0
) ;check
(check
  (with-output-to-string (lambda ()
                           (sh-stem-eval (bash->sh-stem "if false; then true; else false; fi; echo $?"))
                         ) ;lambda
  ) ;with-output-to-string
  =>
  "1\n"
) ;check

;; for 循环取最后一次迭代体退出码
(check
  (with-output-to-string (lambda ()
                           (sh-stem-eval (bash->sh-stem "for x in 1 2; do false; done; echo $?"))
                         ) ;lambda
  ) ;with-output-to-string
  =>
  "1\n"
) ;check

;; 命令替换：进入时继承外层 $?，内部命令正常更新
;; （bash 可观测行为；gfsh 不支持子 shell，故无独立作用域）
(sh-set-last-status! 7)
(check
  (with-output-to-string (lambda () (sh-stem-eval (bash->sh-stem "echo $(echo $?)")))
  ) ;with-output-to-string
  =>
  "7\n"
) ;check
;; 命令替换成功后外层 $? 反映包裹命令（echo）的退出码 0
(sh-set-last-status! 0)
(check (sh-stem-eval (bash->sh-stem "echo $(false); echo $?")) => 0)
(check
  (with-output-to-string (lambda () (sh-stem-eval (bash->sh-stem "echo $(false); echo $?")))
  ) ;with-output-to-string
  =>
  "\n0\n"
) ;check

(check-report)
