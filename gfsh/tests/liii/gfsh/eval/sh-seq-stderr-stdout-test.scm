;; sh-stem-eval 外部命令 2>&1 输出回归
;; 验证 stderr 合并到 stdout 时，普通外部命令与命令序列不丢输出。
;;
;; 语法
;; ----
;; (sh-stem-eval stem)
;;
;; 参数
;; ----
;; stem : pair?
;; 包含 sh-err 'stdout 外部命令重定向的 sh-stem AST。
;;
;; 返回值
;; -----
;; integer?
;; 外部命令退出码；stdout 与 stderr 的合并文本回显到当前输出端口，
;; stdout 另行重定向时不在终端重复回显。

(import (scheme base) (scheme file) (scheme read) (liii check) (liii gfsh eval))

(check-set-mode! 'report-failed)

;; run 只返回退出码，若直接使用 :stderr 'stdout，其 stdout 捕获值会被
;; 丢弃，序列只剩后续命令。
(let ((output
        (with-output-to-string
          (lambda ()
            (check
              (sh-stem-eval '(sh-seq (sh-err 'stdout (printf "SEQ-OUT\n"))
                               (echo "SEQ-DONE")))
              =>
              0
            ) ;check
          ) ;lambda
        ) ;with-output-to-string
      ) ;output
     ) ;
  (check output => "SEQ-OUT\nSEQ-DONE\n")
) ;let

;; stdout 另行重定向时，2>&1 只合并 stderr，不得在终端重复回显。
(check
  (with-output-to-string
    (lambda ()
      (check
        (sh-stem-eval '(sh-err 'stdout
                         (sh-out "gfsh_seq_stderr_out.txt"
                           (printf "FILE-ONLY\n")))
        ) ;sh-stem-eval
        =>
        0
      ) ;check
    ) ;lambda
  ) ;with-output-to-string
  =>
  ""
) ;check
(when (file-exists? "gfsh_seq_stderr_out.txt")
  (call-with-input-file "gfsh_seq_stderr_out.txt"
    (lambda (p) (check (read-line p) => "FILE-ONLY"))
  ) ;call-with-input-file
  (delete-file "gfsh_seq_stderr_out.txt")
) ;when

(check-report)
