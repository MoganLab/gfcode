;; sh-msys-suggest
;; 针对 MSYS 风格路径给出可读的 Windows 风格建议，并与重定向目标校验
;; 联动：/c/... → C:/...、/tmp/... → $TMP/...，其余 / 开头路径提示
;; 使用真实 Windows 路径。
;;
;; 语法
;; ----
;; (sh-msys-suggest target)
;;
;; 参数
;; ----
;; target : string?
;; MSYS 风格路径字符串（以 / 开头）。
;;
;; 返回值
;; -----
;; string?
;; 对应的 Windows 风格建议路径：盘符映射给出 C:/... 形式，
;; 挂载点 /tmp 给出 $TMP/...，其余提示无对应 Windows 路径。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii os)
  (liii gfsh state)
  (liii gfsh eval)
) ;import

(check-set-mode! 'report-failed)

;; 盘符映射 /c/... → C:/...，/c → C:/
(check (sh-msys-suggest "/c/Users/darcy") => "C:/Users/darcy")
(check (sh-msys-suggest "/c") => "C:/")
(check (sh-msys-suggest "/c/") => "C:/")
;; 大小写盘符统一转大写
(check (sh-msys-suggest "/d/src") => "D:/src")

;; 挂载点 /tmp/... → $TMP/...，/tmp → $TMP
(check (sh-msys-suggest "/tmp") => "$TMP")
(check (sh-msys-suggest "/tmp/foo/bar") => "$TMP/foo/bar")

;; 其余 / 开头路径无通用 Windows 映射，提示使用真实路径
(check (sh-msys-suggest "/usr/bin")
  =>
  "no equivalent Windows path; please use a real Windows path"
) ;check

;; MSYS 风格路径与重定向目标校验联动：Windows 上重定向目标为
;; /c/... /tmp/... 时抛 value-error，不会误建 ./c/... 垃圾目录。
(when (os-windows?)
  ;; > /c/... 应报错
  (check-catch 'value-error
    (sh-stem-eval '(sh-out "/c/Users/darcy/x.txt" (echo "hi")))
  ) ;check-catch
  ;; >> /tmp/... 应报错
  (check-catch 'value-error (sh-stem-eval '(sh-append "/tmp/x.log" (echo "hi"))))
  ;; 2> /c/... 应报错
  (check-catch 'value-error (sh-stem-eval '(sh-err "/c/err.log" (echo "hi"))))
  ;; < /tmp/... 应报错
  (check-catch 'value-error (sh-stem-eval '(sh-in "/tmp/in.txt" (cat))))
  ;; /dev/null 不受影响（已映射为 'discard）
  (check (sh-stem-eval '(sh-out "/dev/null" (echo "hi"))) => 0)
) ;when

(check-report)
