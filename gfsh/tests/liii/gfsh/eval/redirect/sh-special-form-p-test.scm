;; sh-special-form-p
;; 特殊形式判定（管道成员与后台任务共用）。
;;
;; 语法
;; ----
;; (sh-special-form? sym)
;;
;; 参数
;; ----
;; sym : symbol?
;; 待判定的符号。
;;
;; 返回值
;; -----
;; boolean?
;; sym 属于 sh 组合子 / 重定向 / 内部标记 / command 等特殊形式时返回 #t，
;; 否则返回 #f（普通命令可作外部命令派生）。

(import (scheme base) (liii check) (liii gfsh eval redirect))

(check-set-mode! 'report-failed)

;; 组合子与重定向
(check-true (and (sh-special-form? 'sh-and) #t))
(check-true (and (sh-special-form? 'sh-or) #t))
(check-true (and (sh-special-form? 'sh-seq) #t))
(check-true (and (sh-special-form? 'sh-not) #t))
(check-true (and (sh-special-form? 'sh-if) #t))
(check-true (and (sh-special-form? 'sh-pipe) #t))
(check-true (and (sh-special-form? 'sh-bg) #t))
(check-true (and (sh-special-form? 'sh-set) #t))
(check-true (and (sh-special-form? 'sh-for) #t))
(check-true (and (sh-special-form? 'sh-out) #t))
(check-true (and (sh-special-form? 'sh-append) #t))
(check-true (and (sh-special-form? 'sh-err) #t))
(check-true (and (sh-special-form? 'sh-in) #t))
(check-true (and (sh-special-form? 'sh-group) #t))

;; 内部标记与内建
(check-true (and (sh-special-form? 'gfsh) #t))
(check-true (and (sh-special-form? 'env) #t))
(check-true (and (sh-special-form? 'noop) #t))
(check-true (and (sh-special-form? 'command) #t))

;; 普通命令返回 #f
(check-false (sh-special-form? 'echo))
(check-false (sh-special-form? 'ls))
(check-false (sh-special-form? 'gf))

;; 参数个数错误
(check-catch 'wrong-number-of-args (sh-special-form?))
(check-catch 'wrong-number-of-args (sh-special-form? 'echo #f))

(check-report)
