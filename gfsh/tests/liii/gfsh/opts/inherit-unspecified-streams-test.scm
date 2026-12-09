;; inherit-unspecified-streams
;; 未显式指定的流补 'inherit。
;;
;; 语法
;; ----
;; (inherit-unspecified-streams opts)
;;
;; 参数
;; ----
;; opts : list?
;; opts plist。
;;
;; 返回值
;; -----
;; list?
;; 末尾追加 :stdout 'inherit（若未声明 :stdout）和 :stderr 'inherit
;; （若未声明 :stderr）后的 opts plist；已声明的流原样保留。

(import (scheme base) (liii check) (liii gfsh opts))

(check-set-mode! 'report-failed)

;; 两者都未声明：补两个 inherit
(check (inherit-unspecified-streams '()) => '(:stdout inherit :stderr inherit))

;; 只声明 :stdout：补 :stderr inherit
(check (inherit-unspecified-streams '(:stdout "f"))
  =>
  '(:stdout "f" :stderr inherit)
) ;check

;; 只声明 :stderr：补 :stdout inherit
(check (inherit-unspecified-streams '(:stderr "e"))
  =>
  '(:stderr "e" :stdout inherit)
) ;check

;; 两者都声明：原样返回
(check (inherit-unspecified-streams '(:stdout "f" :stderr "e"))
  =>
  '(:stdout "f" :stderr "e")
) ;check

;; 非流 key 不影响补 inherit
(check (inherit-unspecified-streams '(:timeout 10))
  =>
  '(:timeout 10 :stdout inherit :stderr inherit)
) ;check

;; 参数个数错误
(check-catch 'wrong-number-of-args (inherit-unspecified-streams))
(check-catch 'wrong-number-of-args (inherit-unspecified-streams '() #f))

(check-report)
