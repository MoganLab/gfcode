;; pi-resolve-path
;; 解析工具参数中的路径为绝对路径
;;
;; 语法
;; ----
;; (pi-resolve-path ...)
;;
;; 参数
;; ----
;; 见各断言场景：本测试按用例组织，覆盖典型入参。
;;
;; 返回值
;; ------
;; 见各断言场景：按被测函数实际返回值断言。

(import (scheme base)
  (liii check)
  (liii os)
  (liii path)
  (liii gfsh state)
  (liii pi code core tools read)
) ;import

(check-set-mode! 'report-failed)

;; pi-resolve-path
;; 将相对路径或带 ~ 的路径解析为规范的绝对路径。
(let ((p (pi-resolve-path "tools/pi/tests/fixtures/sample.txt" "/tmp")))
  (check-true (string? p))
  (check-true (path-absolute? (path p)))
) ;let

;; Windows 下 POSIX/MSYS 路径规范化为真实绝对路径后解析（文件工具支持 /tmp、
;; /c/... 输入）；非 Windows 原样解析。
(when (os-windows?)
  (let ((tmp (sh-tmp-dir)))
    (check (pi-resolve-path "/tmp/a.txt" "/cwd")
      =>
      (path->string (path-resolve (path (string-append tmp "/a.txt"))))
    ) ;check
    (check (pi-resolve-path "/c/Users/x" "/cwd")
      =>
      (path->string (path-resolve (path "C:/Users/x")))
    ) ;check
  ) ;let
) ;when

(check-report)
