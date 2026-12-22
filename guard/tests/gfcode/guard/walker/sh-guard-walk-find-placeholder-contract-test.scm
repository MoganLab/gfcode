;; sh-guard-walk-find-placeholder-contract
;; 验证 find -exec 占位符替换不把 unknown-write-target 符号塞入 args：
;; 当起点无法静态定址时，{} 应替换为 #f（符合 args 仅含字符串/#f 的契约），
;; 下游权限解析仍标为 unknown-write-target。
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
;; 每项为 bash invocation 关联列表。占位符无法定址时 args 中对应位为 #f，
;; 不出现 unknown-write-target 符号。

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
  (let loop ((rest calls))
    (cond ((null? rest) (error 'test-error "command not found"))
          ((equal? (field (car rest) 'command) name) (car rest))
          (else (loop (cdr rest)))
    ) ;cond
  ) ;let
) ;define

;; 起点 cwd 未知（cd 到动态目录）后 find . -exec rm {} +：{} 无法定址，
;; args 中 {} 位应为 #f，而非 unknown-write-target 符号；写目标仍为
;; unknown-write-target（fail-closed）。
(let ((calls (sh-guard-walk (bash->sh-stem "cd $D && find . -exec rm {} +") "/ws")))
  (let ((rm-inv (find-by-command calls "rm")))
    (check (field rm-inv 'command) => "rm")
    ;; args 不含 unknown-write-target 符号
    (check-true
      (not (memq 'unknown-write-target (field rm-inv 'args)))
    ) ;check-true
    ;; args 中 {} 位被替换为 #f（其余操作数为字符串或 #f）
    (check-true (pair? (member #f (field rm-inv 'args))))
    ;; 写目标仍 fail-closed 为 unknown-write-target
    (check (field rm-inv 'write-target) => 'unknown-write-target)
  ) ;let
) ;let

;; 多起点 find a ../outside -exec rm {} +：{} 无法定址为单一起点，
;; args 中 {} 位为 #f，不含符号；写目标 unknown-write-target。
(let ((calls (sh-guard-walk (bash->sh-stem "find a ../outside -exec rm {} +") "/ws")))
  (let ((rm-inv (find-by-command calls "rm")))
    (check (field rm-inv 'command) => "rm")
    (check-true
      (not (memq 'unknown-write-target (field rm-inv 'args)))
    ) ;check-true
    (check (field rm-inv 'write-target) => 'unknown-write-target)
  ) ;let
) ;let

;; 起点可定（cwd 已知）时 {} 替换为起点绝对路径字符串，args 中无符号。
(let ((calls (sh-guard-walk (bash->sh-stem "find src -exec rm {} +") "/ws")))
  (let ((rm-inv (find-by-command calls "rm")))
    (check (field rm-inv 'command) => "rm")
    (check-true
      (not (memq 'unknown-write-target (field rm-inv 'args)))
    ) ;check-true
  ) ;let
) ;let

(check-report)
