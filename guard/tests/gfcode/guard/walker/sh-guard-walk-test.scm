;; sh-guard-walk
;; 遍历 sh-stem，返回静态命令调用及动态参数标记，不执行命令或展开变量。
;;
;; 语法
;; ----
;; (sh-guard-walk ast)
;;
;; 参数
;; ----
;; ast : pair?
;; bash->sh-stem 产生的 sh-stem。
;;
;; 返回值
;; ----
;; list?
;; 每项为 command、args、dynamic-command?、dynamic-args? 关联列表。
;; 动态命令名、非法节点和非法动态词抛 sh-guard-analysis-error。

(set! *load-path*
  (append (list "." ".." "../.." "../../.." "../../../.." "../../../../..")
    *load-path*
  ) ;append
) ;set!

(import (scheme base) (liii check) (liii gfsh parser) (gfcode guard walker))
(check-set-mode! 'report-failed)

(define (field invocation key)
  (cdr (assq key invocation))
) ;define

(let ((calls (sh-guard-walk (bash->sh-stem "git status"))))
  (check (length calls) => 1)
  (check (field (car calls) 'command) => "git")
  (check (field (car calls) 'args) => '("status"))
  (check (field (car calls) 'dynamic-args?) => #f)
) ;let

(let ((calls (sh-guard-walk (bash->sh-stem "echo \"Hello World\""))))
  (check (field (car calls) 'args) => '("Hello World"))
) ;let

(check (length (sh-guard-walk (bash->sh-stem "true && false || echo ok"))) => 3)
(check (length (sh-guard-walk (bash->sh-stem "echo ok | cat && git status")))
  =>
  3
) ;check
(check (length (sh-guard-walk (bash->sh-stem "if true; then echo yes; else echo no; fi"))
       ) ;length
  =>
  3
) ;check
(check (length (sh-guard-walk (bash->sh-stem "(echo one) &"))) => 1)
(check (length (sh-guard-walk (bash->sh-stem "{ echo one; echo two; }"))) => 2)
(check (length (sh-guard-walk (bash->sh-stem "for x in a b; do echo $x; done")))
  =>
  1
) ;check
(check (length (sh-guard-walk (bash->sh-stem "echo $(date)"))) => 2)
(check (length (sh-guard-walk (bash->sh-stem "echo hi > out.txt"))) => 1)
(check (length (sh-guard-walk (bash->sh-stem "echo hi > $(mktemp)"))) => 2)
(check (length (sh-guard-walk (bash->sh-stem "echo hi 2>&1"))) => 1)
(check (length (sh-guard-walk (bash->sh-stem "echo hi 2>err.log 2>&1"))) => 1)
(check (length (sh-guard-walk (bash->sh-stem "echo hi | head -1 2>&1"))) => 2)
(check
  (length
    (sh-guard-walk (bash->sh-stem "printf 'simple echo\\n' | head -1 2>&1"))
  ) ;length
  =>
  2
) ;check
(check (length (sh-guard-walk (bash->sh-stem "cat <<'EOF'\necho data\nEOF")))
  =>
  1
) ;check
(check (length (sh-guard-walk (bash->sh-stem "FOO=bar git status"))) => 1)
(check
  (field (car (sh-guard-walk (bash->sh-stem "env FOO=bar git status"))) 'command)
  =>
  "git"
) ;check
(check
  (field (car (sh-guard-walk (bash->sh-stem "echo $VALUE"))) 'dynamic-args?)
  =>
  #t
) ;check
(check-catch 'sh-guard-analysis-error (sh-guard-walk '(sh-cmd (echo))))
(check-catch 'sh-guard-analysis-error
  (sh-guard-walk '((sh-ref "CMD") "status"))
) ;check-catch

(check-report)
