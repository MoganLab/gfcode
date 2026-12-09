;; opts-has-p
;; 检查 opts plist 中是否已声明某 key。
;;
;; 语法
;; ----
;; (opts-has? opts key)
;;
;; 参数
;; ----
;; opts : list?
;; opts plist。
;; key : symbol?
;; 要检查的键。
;;
;; 返回值
;; -----
;; 已声明返回 #t，未声明或空 plist 返回 #f。

(import (scheme base) (liii check) (liii gfsh opts))

(check-set-mode! 'report-failed)

;; 已声明返回 #t
(check-true (opts-has? '(:stdout "f" :stderr "e") :stdout))
(check-true (opts-has? '(:stdout "f" :stderr "e") :stderr))

;; 未声明返回 #f
(check-false (opts-has? '(:stdout "f") :stderr))

;; 空 plist 返回 #f
(check-false (opts-has? '() :stdout))

;; 奇数长度 plist（尾 lone key）不计为声明
(check-false (opts-has? '(:stdout) :stdout))

;; 参数个数错误
(check-catch 'wrong-number-of-args (opts-has? '()))
(check-catch 'wrong-number-of-args (opts-has? '(:stdout "f") :stdout #f))

(check-report)
