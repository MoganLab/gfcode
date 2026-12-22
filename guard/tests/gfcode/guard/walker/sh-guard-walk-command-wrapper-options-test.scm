;; sh-guard-walk-command-wrapper-options
;; command/builtin 包装器选项解析：command -p 使用默认 PATH（跳过）、
;; command -- 结束选项、command -v/-V 报告模式不执行（无写目标）、不支持
;; 选项抛 sh-guard-analysis-error。builtin 不接食自身选项。验证包装后的
;; 写目标仍参与裁决，不被选项绕过。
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
;; command -p/-- 包装的写命令产生对应写目标；-v/-V 报告模式无写目标；
;; 不支持选项抛 sh-guard-analysis-error；builtin 包装照常分析。

(import (scheme base)
  (liii check)
  (liii os)
  (liii path)
  (liii gfsh parser)
  (gfcode guard walker)
) ;import
(check-set-mode! 'report-failed)

(define (field invocation key)
  (cdr (assq key invocation))
) ;define

(define (find-by-command calls name)
  (let loop
    ((rest calls))
    (cond ((null? rest) (error 'test-error "command not found"))
          ((equal? (field (car rest) 'command) name) (car rest))
          (else (loop (cdr rest)))
    ) ;cond
  ) ;let
) ;define

(define (target-name inv)
  (path-name (path (field inv 'write-target)))
) ;define

(define (target-parent-name inv)
  (path-name (path-parent (path (field inv 'write-target))))
) ;define

;; command -p 包装的 touch：-p 被跳过，touch 写目标按 cwd 解析到工作区外。
(let ((calls (sh-guard-walk (bash->sh-stem "command -p touch ../outside") "/ws")))
  (let ((inv (find-by-command calls "touch")))
    (check (field inv 'command) => "touch")
    (check (target-name inv) => "outside")
    (check (target-parent-name inv) => (path-name (path-parent (path "/ws"))))
  ) ;let
) ;let

;; command -- 结束选项后的 touch：-- 被跳过，touch 照常分析。
(let ((calls (sh-guard-walk (bash->sh-stem "command -- touch ../outside") "/ws")))
  (let ((inv (find-by-command calls "touch")))
    (check (field inv 'command) => "touch")
    (check (target-parent-name inv) => (path-name (path-parent (path "/ws"))))
  ) ;let
) ;let

;; command -v 报告模式：打印命令位置后退出，不执行，无写目标、无嵌套调用。
(let ((calls (sh-guard-walk (bash->sh-stem "command -v touch") "/ws")))
  (check calls => '())
) ;let

;; command -V 报告模式：同 -v。
(let ((calls (sh-guard-walk (bash->sh-stem "command -V touch") "/ws")))
  (check calls => '())
) ;let

;; command -p cd 外泄：touch 按新 cwd 解析到工作区外。
(let ((calls (sh-guard-walk (bash->sh-stem "command -p cd ..; touch a.txt") "/ws")))
  (let ((inv (find-by-command calls "touch")))
    (check (target-parent-name inv) => (path-name (path-parent (path "/ws"))))
  ) ;let
) ;let

;; command -- 后的 -p 是命令参数而非选项：echo -p 无写目标。
(let ((calls (sh-guard-walk (bash->sh-stem "command -- echo -p") "/ws")))
  (let ((inv (find-by-command calls "echo")))
    (check (field inv 'command) => "echo")
    (check (field inv 'write-target) => #f)
  ) ;let
) ;let

;; builtin 包装的 touch：照常分析写目标。
(let ((calls (sh-guard-walk (bash->sh-stem "builtin touch ../outside") "/ws")))
  (let ((inv (find-by-command calls "touch")))
    (check (field inv 'command) => "touch")
    (check (target-parent-name inv) => (path-name (path-parent (path "/ws"))))
  ) ;let
) ;let

;; 不支持的 command 选项抛 sh-guard-analysis-error。
(check-catch 'sh-guard-analysis-error
  (sh-guard-walk (bash->sh-stem "command -x touch a"))
) ;check-catch

;; command -- 后无命令：报告模式同样无写目标。
(let ((calls (sh-guard-walk (bash->sh-stem "command --") "/ws")))
  (check calls => '())
) ;let

(check-report)
