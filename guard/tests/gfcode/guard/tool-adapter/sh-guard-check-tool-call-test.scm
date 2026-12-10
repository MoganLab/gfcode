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
  (liii os)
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

;; 工作区外的 edit / write 被默认规则拦截。路径取根目录下的探测文件：仓库
;; 恰好位于临时目录时，"../outside.txt" 会被 allow.*.tmpdir 放行。

(define outside-path
  (if (os-windows?)
    "C:\\gf-guard-outside-probe.txt"
    "/gf-guard-outside-probe.txt"
  ) ;if
) ;define

;; path 取变量时不能直接 quote，否则 payload 里留下的是符号而不是字符串。

(define (file-payload tool raw-path)
  (list (cons 'tool tool) (cons 'input (list (cons 'path raw-path))))
) ;define

(check (default-listener (file-payload "edit" outside-path))
  =>
  (list 'block "禁止编辑工作区之外的文件")
) ;check
(check (default-listener (file-payload "write" outside-path))
  =>
  (list 'block "禁止向工作区之外的文件写入")
) ;check

;; 系统临时目录（@tmpdir token）内的 edit / write 放行：allow 优先级 30 高于
;; 工作区外拦截的 20。用 TMPDIR 固定探测目录，避免依赖宿主机的临时目录布局。

(define saved-tmpdir (getenv "TMPDIR"))

(define tmpdir-probe-root
  (string-append
    (path->string (path-parent (path (getcwd))))
    "/gf-guard-tmpdir-probe"
  ) ;string-append
) ;define

(define tmpdir-probe-file (string-append tmpdir-probe-root "/probe.txt"))
(check-true (putenv "TMPDIR" tmpdir-probe-root))
(check (default-listener (file-payload "write" tmpdir-probe-file)) => 'continue)
(check (default-listener (file-payload "edit" tmpdir-probe-file)) => 'continue)
(check-true (putenv "TMPDIR" (if (string? saved-tmpdir) saved-tmpdir "")))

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
