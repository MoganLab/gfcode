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
  (liii string)
  (liii path)
  (liii tempfile)
  (liii gfsh eval)
  (liii gfsh parser)
  (liii gfsh state)
) ;import

(check-set-mode! 'report-failed)

(with-temp-dir
  (lambda (dir)
    (let* ((cwd (getcwd))
           (bash-dir (string-replace dir "\\" "/"))
           (var-file (path->string (path-join dir "out.txt")))
           (sub-file (path->string (path-join dir "sub.txt")))
           (err-file (path->string (path-join dir "err.txt")))
           (literal-var (path->string (path-join cwd "$GFSH_RD_VAR")))
           (literal-dir (path->string (path-join cwd "$GFSH_RD_DIR")))
           (literal-err (path->string (path-join cwd "$GFSH_RD_ERR")))
          ) ;
      ;; WORD 形式 > $VAR：变量展开为真实路径后落盘
      (sh-var-set! "GFSH_RD_VAR" (string-append bash-dir "/out.txt"))
      (check (sh-stem-eval (bash->sh-stem "echo hello > $GFSH_RD_VAR")) => 0)
      (check (file-exists? literal-var) => #f)
      (check (file-exists? var-file) => #t)
      (check (call-with-input-file var-file (lambda (p) (read-line p))) => "hello")

      ;; 双引号拼接形式 > "$VAR/sub"：sh-concat 节点展开后落盘
      (sh-var-set! "GFSH_RD_DIR" bash-dir)
      (check (sh-stem-eval (bash->sh-stem "echo hi > \"$GFSH_RD_DIR/sub.txt\"")) => 0)
      (check (file-exists? literal-dir) => #f)
      (check (file-exists? sub-file) => #t)
      (check (call-with-input-file sub-file (lambda (p) (read-line p))) => "hi")

      ;; 2> $ERR：stderr 重定向目标同样展开
      (sh-var-set! "GFSH_RD_ERR" (string-append bash-dir "/err.txt"))
      ;; ls .missing 的 stderr 进入展开后的 err 文件（ls 对不存在的文件返回 2）
      (check (sh-stem-eval (bash->sh-stem "ls .missing 2> $GFSH_RD_ERR")) => 2)
      (check (file-exists? literal-err) => #f)
      (check (file-exists? err-file) => #t)
    ) ;let*
  ) ;lambda
) ;with-temp-dir

(check-report)
