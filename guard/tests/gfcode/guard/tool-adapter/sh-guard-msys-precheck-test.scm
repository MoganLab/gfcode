;; 文件工具 Windows 路径处理：/tmp 与单字母盘符路径规范化为真实绝对路径后
;; 交策略匹配，不再笼统报 outside-workspace；无通用映射的挂载点仍提示 MSYS。
;; 仅在 Windows 上断言；非 Windows 跳过。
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
;; 返回 tool_call 监听器 procedure?。read / edit / write 的 /tmp 与单字母盘符
;; 路径规范化后走正常策略匹配；/usr 等无通用映射的挂载点仍 block 并给出
;; Windows 风格建议（不含 gfsh 前缀）；非 MSYS 路径不受影响。

(import (scheme base)
  (liii check)
  (liii os)
  (liii path)
  (liii gfsh state)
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
  ;; /tmp/... 规范化为真实临时目录后由 allow.*.tmpdir 放行（write/edit）。
  (check (default-listener (file-payload "write" "/tmp/hello.txt")) => 'continue)
  (check (default-listener (file-payload "edit" "/tmp/hello.txt")) => 'continue)
  ;; read 未受管策略，规范化后放行。
  (check (default-listener (file-payload "read" "/tmp/hello.txt")) => 'continue)

  ;; /c/... 盘符映射为 C:/... 后按工作区判定：工作区外仍被 outside-workspace
  ;; 拦截（回归既有文案），不再报 MSYS 文案。
  (check (default-listener (file-payload "edit" "/c/Users/darcy/x.txt"))
    =>
    (list 'block "禁止编辑工作区之外的文件")
  ) ;check
  (check (default-listener (file-payload "read" "/c/x.txt")) => 'continue)

  ;; 无通用映射的挂载点仍 block 并给出 MSYS 文案（含 Windows 风格建议）。
  (check (default-listener (file-payload "write" "/usr/bin/x"))
    =>
    (list 'block
      "write: MSYS-style path not supported: \"/usr/bin/x\"; please use Windows style, e.g. \"no equivalent Windows path; please use a real Windows path\""
    ) ;list
  ) ;check

  ;; 非 MSYS 路径不受影响：工作区内的 read / write 仍放行。
  (check (default-listener (file-payload "read" "README.md")) => 'continue)
  (check (default-listener (file-payload "write" "notes.txt")) => 'continue)
  ;; 工作区外、非 MSYS 路径仍由 outside-workspace 规则拦截。
  (check (default-listener (file-payload "write" "C:\\gf-guard-msys-outside.txt"))
    =>
    (list 'block "禁止向工作区之外的文件写入")
  ) ;check
) ;when

(check-report)
