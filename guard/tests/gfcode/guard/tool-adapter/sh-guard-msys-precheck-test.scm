;; Plan A 行为验证：guard 阶段先于 outside-workspace 规则拦截 MSYS 路径。
;; 仅在 Windows 上断言；非 Windows 跳过（MSYS 检测不生效，outside-workspace
;; 仍按相对路径误解析由既有用例覆盖）。
;;
;; 语法
;; ----
;; (sh-guard-check-tool-call cwd [builtin-path user-path project-path])
;;
;; 参数
;; ----
;; cwd : string?，项目工作目录；opt-paths 为可选三层配置路径
;;
;; 返回值
;; ------
;; 返回 tool_call 监听器 procedure?。对 read / edit / write 的 MSYS 风格路径
;; （/c/... /tmp/... /usr/...）在策略匹配前即 block，文案为 gfsh 统一
;; MSYS 提示（含 Windows 风格建议）；非 MSYS 路径不受影响。

(import (scheme base)
  (liii check)
  (liii os)
  (liii path)
  (gfcode guard config)
  (gfcode guard tool-adapter)
) ;import
(check-set-mode! 'report-failed)

(define default-listener
  (sh-guard-check-tool-call "."
    (sh-guard-default-policy-path)
    (path->string (path-join (path-temp-dir) "gf-guard-msys-absent-user.json"))
    (path->string (path-join (path-temp-dir) "gf-guard-msys-absent-project.json"))
  ) ;sh-guard-check-tool-call
) ;define

(define (file-payload tool raw-path)
  (list (cons 'tool tool) (cons 'input (list (cons 'path raw-path))))
) ;define

(when (os-windows?)
  ;; /tmp/... 不再被笼统报"禁止向工作区之外的文件写入"，而是给出 MSYS 文案。
  (check (default-listener (file-payload "write" "/tmp/hello.txt"))
    =>
    (list 'block
      "gfsh: write: MSYS-style path not supported: \"/tmp/hello.txt\"; please use Windows style, e.g. \"$TMP/hello.txt\""
    ) ;list
  ) ;check

  ;; /c/... 盘符映射同样先命中 MSYS 文案。
  (check (default-listener (file-payload "edit" "/c/Users/darcy/x.txt"))
    =>
    (list 'block
      "gfsh: edit: MSYS-style path not supported: \"/c/Users/darcy/x.txt\"; please use Windows style, e.g. \"C:/Users/darcy/x.txt\""
    ) ;list
  ) ;check

  ;; read 同样受 guard 阶段 MSYS 预检保护（read 未受管策略，但形态预检先行）。
  (check (default-listener (file-payload "read" "/c/x.txt"))
    =>
    (list 'block
      "gfsh: read: MSYS-style path not supported: \"/c/x.txt\"; please use Windows style, e.g. \"C:/x.txt\""
    ) ;list
  ) ;check

  ;; 无通用映射的挂载点也拦截。
  (check-true
    (and (pair? (default-listener (file-payload "write" "/usr/bin/x")))
      (eq? (car (default-listener (file-payload "write" "/usr/bin/x"))) 'block)
    ) ;and
  ) ;check-true

  ;; 非 MSYS 路径不受影响：工作区内的 read / write 仍放行。
  (check (default-listener (file-payload "read" "README.md")) => 'continue)
  (check (default-listener (file-payload "write" "notes.txt")) => 'continue)
  ;; 工作区外、非 MSYS 路径仍由 outside-workspace 规则拦截（回归既有文案）。
  (check (default-listener (file-payload "write" "C:\\gf-guard-msys-outside.txt"))
    =>
    (list 'block "禁止向工作区之外的文件写入")
  ) ;check
) ;when

(check-report)
