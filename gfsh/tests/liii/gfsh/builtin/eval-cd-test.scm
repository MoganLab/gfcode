;; eval-cd
;; 内建 cd：切换工作目录，失败返回退出码 1 而非抛错。
;;
;; 语法
;; ----
;; (eval-cd args)
;;
;; 参数
;; ----
;; args : list?
;; 已展开的参数列表；空列表表示 cd 到 HOME。
;;
;; 返回值
;; -----
;; integer?
;; 成功返回 0，失败返回 1。

(import (scheme base) (liii check) (liii os) (liii gfsh builtin))

(check-set-mode! 'report-failed)

(let ((orig-dir (getcwd)))
  ;; 目录不存在：返回 1，不抛 file-not-found-error，不改 cwd
  (check (eval-cd '("gfsh_no_such_dir_xyz")) => 1)
  (check (getcwd) => orig-dir)
  ;; 非字符串目标：返回 1，不抛 type-error
  (check (eval-cd '(42)) => 1)
  ;; 成功切换后恢复
  (check (eval-cd (list (os-temp-dir))) => 0)
  (chdir orig-dir)
  (check (getcwd) => orig-dir)
) ;let

;; MSYS 风格路径拦截：仅 Windows 上 cd 不识别 /c/... /tmp/...，
;; 直接返回 1 并提示改用 Windows 风格，不改 cwd。
(when (os-windows?)
  (let ((orig-dir (getcwd)))
    (check (eval-cd '("/c/Users/darcy")) => 1)
    (check (getcwd) => orig-dir)
    (check (eval-cd '("/c")) => 1)
    (check (getcwd) => orig-dir)
    (check (eval-cd '("/tmp")) => 1)
    (check (getcwd) => orig-dir)
    ;; 正确的 Windows 风格不受影响
    (check (eval-cd '("C:/")) => 0)
    (chdir orig-dir)
  ) ;let
) ;when

(check-report)
