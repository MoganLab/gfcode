;; skip-subshell-span
;; $() 配对跳读：引号内、转义的括号不参与配对，词位 # 注释跳到行尾。
;;
;; 语法
;; ----
;; (skip-subshell-span text p len)
;;
;; 参数
;; ----
;; text : string?  bash 源码字符串。
;; p : integer?    指向 '(' 的下标。
;; len : integer?  扫描上界（不含）。
;;
;; 返回值
;; -----
;; integer? 或 #f
;; 匹配 ')' 之后的下标；未闭合返回 #f（闭合 ')' 在 len 前一位时
;; 返回值恰为 len，不能用 len 判未闭合）。

(import (scheme base) (liii check) (liii gfsh escape))

(check-set-mode! 'report-failed)

;; 基础配对：p 指向 '('，返回 ')' 之后的下标
(check (skip-subshell-span "(abc)" 0 5) => 5)
(check (skip-subshell-span "X$(date)Y" 2 9) => 8)
;; 嵌套括号计深
(check (skip-subshell-span "(a(b)c)" 0 7) => 7)
;; 双引号/单引号内的 ( ) 不参与配对

(define (span-at str p)
  (skip-subshell-span str p (string-length str))
) ;define
(check (span-at "(grep \"define (foo\" x)" 0)
  =>
  (string-length "(grep \"define (foo\" x)")
) ;check
(check (span-at "(grep \")foo\" x)" 0) => (string-length "(grep \")foo\" x)"))
(check (span-at "(echo 'a(b')" 0) => (string-length "(echo 'a(b')"))
;; \x 转义的括号不参与配对
(check (span-at "(echo a\\)b)" 0) => (string-length "(echo a\\)b)"))
;; 双引号内嵌套 $() 递归配对，内层引号不终止外层
(check (span-at "$(grep \"(x\" f)" 1) => (string-length "$(grep \"(x\" f)"))
;; 词位 # 注释内的 ) 不闭合；词中 # 不是注释
(check (skip-subshell-span "(echo a #)x\n)" 0 13) => 13)
(check (skip-subshell-span "(echo a#)x" 0 10) => 9)
;; 未闭合返回 #f；闭合在末尾返回 len
(check (skip-subshell-span "(echo a" 0 7) => #f)
(check (skip-subshell-span "$(echo a;b)" 1 11) => 11)
;; 引号外裸 ( 计深后无法配平：未闭合
(check (skip-subshell-span "(echo a(b)" 0 10) => #f)

(check-report)
