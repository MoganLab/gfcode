;; command not found 处理
;; 裸名命令在 PATH 中找不到时，对齐 bash 语义：向 stderr 输出
;; "gfsh: <cmd>: command not found" 并返回退出码 127，而非把底层
;; CreateProcess 的 -2（无符号 4294967294）原样抛给上层。
;;
;; 语法
;; ----
;; (sh-stem-eval '(<bare-cmd> ...))
;;
;; 参数
;; ----
;; bare-cmd : 不带路径分隔符、且 PATH 中不存在的命令名。
;;
;; 返回值
;; -----
;; integer?
;; 命令未找到返回 127（对齐 bash）；正常命令不受影响。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii os)
  (liii string)
  (liii gfsh eval)
  (liii gfsh parser)
  (liii gfsh lookup)
) ;import

(check-set-mode! 'report-failed)

;; 用一个保证不存在的命令名（type 测试同样使用该名）。

(define %no-such "gfsh_no_such_cmd_xyz")

;; 裸名命令未找到：返回 127，不抛错（对齐 bash 的 command not found）
(check (sh-stem-eval (list (string->symbol %no-such))) => 127)
;; 带参数同样返回 127
(check (sh-stem-eval (list (string->symbol %no-such) "-h")) => 127)
(check (sh-stem-eval (list (string->symbol %no-such) "--flag" "arg")) => 127)

;; stderr 含 "command not found"：临时改绑 *stderr* 捕获并恢复
(let ((saved-stderr *stderr*))
  (dynamic-wind (lambda () (set! *stderr* (open-output-string)))
    (lambda ()
      (sh-stem-eval (list (string->symbol %no-such)))
      (check (get-output-string *stderr*)
        =>
        (string-append "gfsh: " %no-such ": command not found\n")
      ) ;check
    ) ;lambda
    (lambda () (set! *stderr* saved-stderr))
  ) ;dynamic-wind
) ;let

;; Windows 上已知可由 scoop 提供的命令，在 command not found 之后
;; 再追加一行 scoop 安装指引。仅在 awk 尚未安装时检验（已装则命令
;; 正常执行、不会触发 not found 路径，避免环境依赖使测试起伏）。
(when (os-windows?)
  (when (null? (find-executables-in-path "awk" #f))
    (let ((saved-stderr *stderr*))
      (dynamic-wind (lambda () (set! *stderr* (open-output-string)))
        (lambda ()
          (sh-stem-eval '(awk --version))
          (check-true
            (string-contains? (get-output-string *stderr*)
              "scoop install main/gawk"
            ) ;string-contains?
          ) ;check-true
        ) ;lambda
        (lambda () (set! *stderr* saved-stderr))
      ) ;dynamic-wind
    ) ;let
  ) ;when
) ;when

;; bash 文本入口同样生效（经 parser 解析后走相同执行路径）
(check (sh-stem-eval (bash->sh-stem (string-append %no-such " -h"))) => 127)

;; 回归：正常命令不受影响，仍正常执行并返回 0
(check (sh-stem-eval '(echo "gfsh cmd-found ok")) => 0)
(check (sh-stem-eval '(sh-and (echo "a") (echo "b"))) => 0)

;; 回归：已存在的命令经 resolve 解析为绝对路径后不再被误判为未找到。
;; ls 命中后 head 已带路径，command-not-found? 应为 #f，照常执行。
(when (os-windows?)
  (check (sh-stem-eval '(sh-out "gfsh_cnf_ls.txt" (ls))) => 0)
  (when (file-exists? "gfsh_cnf_ls.txt")
    (delete-file "gfsh_cnf_ls.txt")
  ) ;when
) ;when

;; 显式路径命令不在本次改进范围（bare-only）：维持现状交底层处理，
;; 不被 command-not-found? 拦截（path-with-dir? 为 #t 跳过检查）。
;; 这里只验证它不会被误报为 command not found——不强制其退出码。
(let ((code (sh-stem-eval (bash->sh-stem "./gfsh_no_such_script_xyz.sh"))))
  (check (integer? code) => #t)
) ;let

(check-report)
