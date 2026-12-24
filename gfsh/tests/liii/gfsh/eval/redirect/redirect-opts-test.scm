;; redirect-opts
;; 单条重定向节点折算为底层 I/O opts（> >> 2> 2>&1 < <<）。
;;
;; 语法
;; ----
;; (redirect-opts op raw-target cmd-subst)
;;
;; 参数
;; ----
;; op : symbol?
;; 重定向操作符（sh-out / sh-append / sh-err / sh-in）。
;; raw-target : any
;; 重定向目标（字符串、'stdout、(quote stdout)、(sh-heredoc ...) 或待展开节点）。
;; cmd-subst : procedure?
;; 目标展开时用到的命令替换函数（即 (lambda (c) (eval-cmd-for-output c sh-stem-eval))）；
;; 字符串/符号等不需展开的目标不会调用它。
;;
;; 返回值
;; -----
;; list?
;; 底层 I/O opts plist（:stdout/:stderr/:stdin + 模式选项）。

(import (scheme base) (liii check) (liii os) (liii gfsh eval redirect))

(check-set-mode! 'report-failed)

;; sh-out：stdout 覆盖写
(check (redirect-opts 'sh-out "f.txt" (lambda (c) #f))
  =>
  '(:stdout "f.txt" :stdout-mode truncate)
) ;check

;; sh-append：stdout 追加写
(check (redirect-opts 'sh-append "f.txt" (lambda (c) #f))
  =>
  '(:stdout "f.txt" :stdout-mode append)
) ;check

;; sh-err 文件：stderr 覆盖写
(check (redirect-opts 'sh-err "e.txt" (lambda (c) #f))
  =>
  '(:stderr "e.txt" :stderr-mode truncate)
) ;check

;; sh-err 'stdout：stderr 合并到 stdout（2>&1）
(check (redirect-opts 'sh-err 'stdout (lambda (c) #f)) => '(:stderr stdout))
(check (redirect-opts 'sh-err ''stdout (lambda (c) #f)) => '(:stderr stdout))

;; sh-in 文件：stdin 从文件读
(check (redirect-opts 'sh-in "in.txt" (lambda (c) #f)) => '(:stdin "in.txt"))

;; sh-in heredoc：stdin 从字符串读
(check (redirect-opts 'sh-in '(sh-heredoc "line1\nline2") (lambda (c) #f))
  =>
  '(:input "line1\nline2")
) ;check

;; /dev/null 映射为 'discard（stdout/stderr）
(check (redirect-opts 'sh-out "/dev/null" (lambda (c) #f))
  =>
  '(:stdout discard :stdout-mode truncate)
) ;check

;; discard + stdin 映射为底层 'null
(check (redirect-opts 'sh-in "/dev/null" (lambda (c) #f)) => '(:stdin null))

;; Windows 上 MSYS 风格路径（/tmp、盘符、不可映射挂载点）一律拦截报 value-error，
;; 不误建 ./tmp/... 等垃圾目录。具体报错文案见 sh-msys-error-message 测试。
(when (os-windows?)
  ;; /tmp 可映射挂载点：拦截
  (check-catch 'value-error (redirect-opts 'sh-out "/tmp/x.log" (lambda (c) #f)))
  ;; 盘符路径 /c/...：拦截
  (check-catch 'value-error (redirect-opts 'sh-append "/c/x.txt" (lambda (c) #f)))
  ;; 不可映射挂载点 /usr/...：拦截
  (check-catch 'value-error (redirect-opts 'sh-err "/usr/bin/x" (lambda (c) #f)))
) ;when

;; 参数个数错误
(check-catch 'wrong-number-of-args (redirect-opts 'sh-out "f"))
(check-catch 'wrong-number-of-args
  (redirect-opts 'sh-out "f" (lambda (c) #f) #f)
) ;check-catch

(check-report)
