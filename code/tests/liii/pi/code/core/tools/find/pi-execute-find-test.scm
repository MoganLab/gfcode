;; pi-execute-find
;; find 工具的执行入口
;;
;; 语法
;; ----
;; (pi-execute-find args . opts)
;;
;; 参数
;; ----
;; args: 工具参数 alist，含 pattern（必填）与 path（默认 "."）、limit（默认 1000）
;; opts: 关键字选项 :cwd :timeout :timed-out?
;;
;; 返回值
;; ------
;; string?，匹配文件列表文本；无匹配时返回提示串；超时抛 error

(import (liii check)
  (liii os)
  (liii string)
  (liii pi code core tools find)
  (liii pi code core session-manager)
) ;import

(check-set-mode! 'report-failed)

;; 无匹配模式返回提示文本
(let ((result (pi-execute-find '(("pattern" . "__no_such_file__zzz__")))))
  (check-true (string? result))
  (check-true (string-contains? result "No files found"))
) ;let

;; 匹配当前目录自身文件（README.md 一定存在于 tests 的上一级源目录）
(let ((result (pi-execute-find '(("pattern" . "*.scm") ("path" . ".")) :cwd (getcwd)))
     ) ;
  (check-true (string? result))
) ;let

;; pattern 非字符串报错
(check-true
  (catch #t
    (lambda () (pi-execute-find '(("pattern" . 123))) #f)
    (lambda args #t)
  ) ;catch
) ;check-true

(check-report)
