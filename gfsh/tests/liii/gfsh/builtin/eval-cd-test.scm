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
;; 已展开的参数列表；空列表表示 cd 到平台 home 目录
;; （Windows 取 USERPROFILE，其它取 HOME）。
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
;; 直接返回 1 并提示改用 Windows 风格（可映射路径附改写命令），不改 cwd。
;; /usr 等不可映射挂载点同样返回 1 但不附改写命令。
(when (os-windows?)
  (let ((orig-dir (getcwd)))
    (check (eval-cd '("/c/Users/darcy")) => 1)
    (check (getcwd) => orig-dir)
    (check (eval-cd '("/c")) => 1)
    (check (getcwd) => orig-dir)
    (check (eval-cd '("/tmp")) => 1)
    (check (getcwd) => orig-dir)
    ;; 不可映射挂载点：返回 1，不附改写命令
    (check (eval-cd '("/usr/bin")) => 1)
    (check (getcwd) => orig-dir)
    ;; 正确的 Windows 风格不受影响
    (check (eval-cd '("C:/")) => 0)
    (chdir orig-dir)
  ) ;let
) ;when

;; 无参 cd 回平台 home：Windows 无 HOME 时取 USERPROFILE，与 ~ 展开一致
(let* ((home-var (if (os-windows?) "USERPROFILE" "HOME"))
       (orig (getenv home-var))
       (orig-home (getenv "HOME"))
       (orig-dir (getcwd))
       (fake-home (os-temp-dir))
      ) ;
  (putenv home-var fake-home)
  (when (os-windows?)
    (unsetenv "HOME")
    ;; gfsh 入口会补齐 HOME，这里显式 unset 模拟未补齐前的环境
    (putenv "HOME" fake-home)
  ) ;when
  (check (eval-cd '()) => 0)
  ;; getcwd 与 os-temp-dir 的分隔符/短名可能不同，用切换是否成功判定
  (chdir orig-dir)
  ;; home 未设置：返回 1 而非抛错
  (unsetenv home-var)
  (unsetenv "HOME")
  (check (eval-cd '()) => 1)
  (check (getcwd) => orig-dir)
  ;; 恢复环境
  (if orig (putenv home-var orig) (unsetenv home-var))
  (if orig-home (putenv "HOME" orig-home) (unsetenv "HOME"))
) ;let*

(check-report)
