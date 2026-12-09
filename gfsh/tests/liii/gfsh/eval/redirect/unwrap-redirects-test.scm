;; unwrap-redirects
;; 剥掉外层的重定向包裹，取出真正要执行的命令节点。
;;
;; 语法
;; ----
;; (unwrap-redirects node)
;;
;; 参数
;; ----
;; node : any
;; 可能被重定向包裹的节点。
;;
;; 返回值
;; -----
;; 剥掉所有外层重定向包裹后的命令节点；非包裹节点原样返回。

(import (scheme base) (liii check) (liii gfsh eval redirect))

(check-set-mode! 'report-failed)

;; 非包裹节点原样返回
(check (unwrap-redirects '(echo "x")) => '(echo "x"))
(check (unwrap-redirects 'cmd) => 'cmd)

;; 单层包裹：剥掉返回内层
(check (unwrap-redirects '(sh-out "f" (echo "x"))) => '(echo "x"))
(check (unwrap-redirects '(sh-in "i" (cat))) => '(cat))

;; 多层嵌套包裹：递归剥到底
(check
  (unwrap-redirects '(sh-out "f" (sh-err "e" (echo "x"))))
  =>
  '(echo "x")
) ;check

(check
  (unwrap-redirects
    '(sh-append "a" (sh-in "i" (sh-err "e" (wc -l))))
  ) ;unwrap-redirects
  =>
  '(wc -l)
) ;check

;; 参数个数错误
(check-catch 'wrong-number-of-args (unwrap-redirects))
(check-catch 'wrong-number-of-args (unwrap-redirects '(echo) #f))

(check-report)
