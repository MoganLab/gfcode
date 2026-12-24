;; sh-msys-rewrite-command
;; 在原始命令文本中把首个被拦截的 MSYS 目标路径替换为等价的 Windows
;; 路径或环境变量，生成可直接执行的改写命令。仅对可映射路径（/tmp、盘符）
;; 生效；/tmp 使用简短的 $TMP，盘符映射结果使用正斜杠。
;;
;; 语法
;; ----
;; (sh-msys-rewrite-command cmd-text target)
;;
;; 参数
;; ----
;; cmd-text : string?
;; 原始命令文本（如 gf sh -c 传入的整条 bash 命令）。
;; target : string?
;; 被拦截的 MSYS 风格路径字符串（以 / 开头）。
;;
;; 返回值
;; -----
;; string? 或 #f
;; target 可映射且 cmd-text 含 target 字面量时返回改写后的完整命令字符串
;; （仅替换首个匹配）；target 不可映射、cmd-text 不含 target、非字符串、
;; 或非 Windows 平台一律返回 #f。

(import (scheme base) (liii check) (liii os) (liii string) (liii gfsh state))

(check-set-mode! 'report-failed)

;; target 不可映射（/usr 等）一律返回 #f（与平台无关）
(check-false (sh-msys-rewrite-command "cat /usr/bin/x" "/usr/bin/x"))
;; cmd-text 不含 target 字面量时返回 #f
(check-false (sh-msys-rewrite-command "echo hi" "/tmp/x.txt"))
;; 非字符串参数返回 #f
(check-false (sh-msys-rewrite-command 42 "/tmp/x"))
(check-false (sh-msys-rewrite-command "echo hi > /tmp/x" 42))

(when (os-windows?)
  ;; 盘符路径：首个匹配替换为正斜杠形式
  (check (sh-msys-rewrite-command "echo hi > /c/Users/darcy/x.txt"
           "/c/Users/darcy/x.txt"
         ) ;sh-msys-rewrite-command
    =>
    "echo hi > C:/Users/darcy/x.txt"
  ) ;check
  ;; /tmp 路径：替换为简短的 $TMP 环境变量
  (check (sh-msys-rewrite-command "echo tst > /tmp/test.txt" "/tmp/test.txt")
    =>
    "echo tst > $TMP/test.txt"
  ) ;check
  ;; 仅替换首个匹配（多次出现只动第一处，避免误改命令其余部分）
  (check (sh-msys-rewrite-command "echo /c/x > /c/x" "/c/x")
    =>
    "echo C:/x > /c/x"
  ) ;check
  ;; $TMP 保持简短，不展开为本机临时目录的完整路径
  (check (sh-msys-rewrite-command "echo x > /tmp/y" "/tmp/y")
    =>
    "echo x > $TMP/y"
  ) ;check
) ;when

(unless (os-windows?)
  ;; 非 Windows：即便 cmd-text 含 target 也不改写
  (check-false (sh-msys-rewrite-command "echo hi > /tmp/x" "/tmp/x"))
) ;unless

(check-report)
