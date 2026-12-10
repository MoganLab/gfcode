;; sh-guard-check-tool-call
;; 加载 cwd 的策略并返回 tool_call 监听器。
;;
;; 语法
;; ----
;; (sh-guard-check-tool-call cwd [builtin-path user-path project-path])
;;
;; 参数
;; ----
;; cwd : string?
;; 项目工作目录。
;;
;; opt-paths : string?
;; 可选的三层配置路径。
;;
;; 返回值
;; ----
;; procedure?
;; 未受管工具 continue；bash / edit / write 按策略返回 continue 或 block。

(set! *load-path*
  (append (list "." ".." "../.." "../../.." "../../../.." "../../../../..")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (liii path)
  (gfcode guard config)
  (gfcode guard tool-adapter)
) ;import
(check-set-mode! 'report-failed)

(define listener (sh-guard-check-tool-call "."))
(check
  (listener '((tool . "read") (input (path . "README.md"))))
  =>
  'continue
) ;check

;; 只用内置默认 policy，隔离用户/项目层配置。

(define (isolated-listener cwd)
  (sh-guard-check-tool-call cwd
    (sh-guard-default-policy-path)
    (path->string (path-join (path-temp-dir) "gf-guard-absent-user.json"))
    (path->string (path-join (path-temp-dir) "gf-guard-absent-project.json"))
  ) ;sh-guard-check-tool-call
) ;define

(define default-listener (isolated-listener "."))

;; 工作区内的 edit / write 放行。
(check
  (default-listener '((tool . "edit") (input (path . "notes.txt"))))
  =>
  'continue
) ;check
(check
  (default-listener '((tool . "write") (input (path . "sub/new.txt"))))
  =>
  'continue
) ;check

;; 工作区外的 edit / write 被默认规则拦截。
(check
  (default-listener '((tool . "edit") (input (path . "../outside.txt"))))
  =>
  (list 'block "禁止编辑工作区之外的文件")
) ;check
(check
  (default-listener '((tool . "write") (input (path . "../outside.txt"))))
  =>
  (list 'block "禁止向工作区之外的文件写入")
) ;check

;; 拿不到 path 时无法判断是否越界，fail-closed。
(check
  (car
    (default-listener '((tool . "edit") (input (content . "x"))))
  ) ;car
  =>
  'block
) ;check

;; bash 仍然只受 bash 规则约束。
(check
  (default-listener '((tool . "bash") (input (command . "echo hi"))))
  =>
  'continue
) ;check
(check
  (car
    (default-listener '((tool . "bash") (input (command . "rm -rf tmp"))))
  ) ;car
  =>
  'block
) ;check

(check-report)
