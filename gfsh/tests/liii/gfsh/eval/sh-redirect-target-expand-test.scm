;; sh-redirect-target-expand
;; 重定向目标里的变量/命令替换展开：> $OUT / > "$OUT/file" 必须把变量
;; 展开为实际路径后落盘，而非把 $OUT 当字面文件名在 cwd 下误建。
;; 验证解析→执行全链路：bash->sh-stem 产出 sh-ref/sh-concat 节点，
;; 执行层 expand-redirect-target 展开为路径并写入文件。
;;
;; 语法
;; ----
;; (sh-stem-eval (bash->sh-stem "echo hello > $VAR"))
;;
;; 参数
;; ----
;; stem : pair?  含 sh-out/sh-append/sh-err/sh-in 包裹的 sh-stem AST，
;; 重定向目标为 sh-ref/sh-concat/sh-cmd 等可展开节点。
;;
;; 返回值
;; -----
;; integer? 命令退出码。变量展开后的真实路径应被创建并写入内容，
;; cwd 下不出现字面 $VAR 文件名。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii os)
  (liii gfsh eval)
  (liii gfsh parser)
  (liii gfsh state)
) ;import

(check-set-mode! 'report-failed)

;; 用 os-temp-dir 取跨平台可写目录作为变量值，避开 MSYS 路径检查
;; （os-temp-dir 在 Windows 返回 C:\...\Temp 风格路径）。
(let ((out-dir (os-temp-dir)) (fname "gfsh_redirect_var_out.txt"))
  (sh-var-set! "GFSH_RD_VAR" (string-append out-dir "/" fname))
  ;; 清理可能残留的同名字面文件（修复前会创建名为 $GFSH_RD_VAR 的文件）
  (when (file-exists? "$GFSH_RD_VAR")
    (delete-file "$GFSH_RD_VAR")
  ) ;when
  (when (file-exists? (string-append out-dir "/" fname))
    (delete-file (string-append out-dir "/" fname))
  ) ;when
  ;; WORD 形式 > $VAR：变量展开为真实路径后落盘
  (check (sh-stem-eval (bash->sh-stem "echo hello > $GFSH_RD_VAR")) => 0)
  ;; 字面文件名 $GFSH_RD_VAR 不应出现在 cwd
  (check (file-exists? "$GFSH_RD_VAR") => #f)
  ;; 展开后的真实路径应包含输出内容
  (check (file-exists? (string-append out-dir "/" fname)) => #t)
  (call-with-input-file (string-append out-dir "/" fname)
    (lambda (p) (check (read-line p) => "hello"))
  ) ;call-with-input-file
  (delete-file (string-append out-dir "/" fname))
) ;let

;; 双引号拼接形式 > "$VAR/sub"：sh-concat 节点展开后落盘
(let ((out-dir (os-temp-dir)))
  (sh-var-set! "GFSH_RD_DIR" out-dir)
  (when (file-exists? "$GFSH_RD_DIR")
    (delete-file "$GFSH_RD_DIR")
  ) ;when
  (when (file-exists? (string-append out-dir "/gfsh_redirect_var_sub.txt"))
    (delete-file (string-append out-dir "/gfsh_redirect_var_sub.txt"))
  ) ;when
  (check (sh-stem-eval (bash->sh-stem "echo hi > \"$GFSH_RD_DIR/gfsh_redirect_var_sub.txt\"")
         ) ;sh-stem-eval
    =>
    0
  ) ;check
  (check (file-exists? "$GFSH_RD_DIR") => #f)
  (check (file-exists? (string-append out-dir "/gfsh_redirect_var_sub.txt"))
    =>
    #t
  ) ;check
  (call-with-input-file (string-append out-dir "/gfsh_redirect_var_sub.txt")
    (lambda (p) (check (read-line p) => "hi"))
  ) ;call-with-input-file
  (delete-file (string-append out-dir "/gfsh_redirect_var_sub.txt"))
) ;let

;; 2> $ERR 与 < $IN：stderr 重定向与 stdin 重定向目标同样展开
(let ((out-dir (os-temp-dir)))
  (sh-var-set! "GFSH_RD_ERR" (string-append out-dir "/gfsh_redirect_var_err.txt"))
  (when (file-exists? "$GFSH_RD_ERR")
    (delete-file "$GFSH_RD_ERR")
  ) ;when
  (when (file-exists? (string-append out-dir "/gfsh_redirect_var_err.txt"))
    (delete-file (string-append out-dir "/gfsh_redirect_var_err.txt"))
  ) ;when
  ;; ls .missing 的 stderr 进入展开后的 err 文件（ls 对不存在的文件返回 2）
  (check (sh-stem-eval (bash->sh-stem "ls .missing 2> $GFSH_RD_ERR")) => 2)
  (check (file-exists? "$GFSH_RD_ERR") => #f)
  (check (file-exists? (string-append out-dir "/gfsh_redirect_var_err.txt"))
    =>
    #t
  ) ;check
  (delete-file (string-append out-dir "/gfsh_redirect_var_err.txt"))
) ;let

(check-report)
