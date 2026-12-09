;; pipe-member-redirect-opts
;; 收集管道成员自带的重定向 opts（> >> 2> 2>&1 < <<）。
;;
;; 语法
;; ----
;; (pipe-member-redirect-opts node cmd-subst)
;;
;; 参数
;; ----
;; node : any
;; 可能被重定向包裹的管道成员节点。
;; cmd-subst : procedure?
;; 目标展开时用到的命令替换函数。
;;
;; 返回值
;; -----
;; list?
;; 成员自带的重定向 opts plist；无包裹返回空。
;; 同 fd 重复时外层整组覆盖内层（含模式选项），不残留内层 append 模式。

(import (scheme base) (liii check) (liii gfsh eval redirect))

(check-set-mode! 'report-failed)

;; 无包裹返回空
(check (pipe-member-redirect-opts '(echo "x") (lambda (c) #f)) => '())

;; 单层 sh-out
(check (pipe-member-redirect-opts '(sh-out "f.txt" (echo "x")) (lambda (c) #f))
  =>
  '(:stdout "f.txt" :stdout-mode truncate)
) ;check

;; 多层不同 fd：互不冲突，各自生效（外层在前，内层追加）
(check
  (pipe-member-redirect-opts '(sh-out "o.txt" (sh-err "e.txt" (echo "x")))
    (lambda (c) #f)
  ) ;pipe-member-redirect-opts
  =>
  '(:stdout "o.txt" :stdout-mode truncate :stderr "e.txt" :stderr-mode truncate)
) ;check

;; 同 fd 重复：外层（靠后写）整组覆盖内层，不残留内层 append
(check
  (pipe-member-redirect-opts '(sh-out "o.txt" (sh-append "o.txt" (echo "x")))
    (lambda (c) #f)
  ) ;pipe-member-redirect-opts
  =>
  '(:stdout "o.txt" :stdout-mode truncate)
) ;check

;; 参数个数错误
(check-catch 'wrong-number-of-args (pipe-member-redirect-opts '(echo)))
(check-catch 'wrong-number-of-args
  (pipe-member-redirect-opts '(echo) (lambda (c) #f) #f)
) ;check-catch

(check-report)
