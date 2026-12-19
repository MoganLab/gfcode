;; expand-arg-list
;; 展开参数列表：逐项展开，sh-cmd 节点做命令替换并按空白分词。
;;
;; 语法
;; ----
;; (expand-arg-list args ev)
;;
;; 参数
;; ----
;; args : list?
;; 待展开的参数列表（字符串字面量与 sh-ref/sh-concat/sh-cmd 等展开节点）。
;; ev : procedure?
;; 命令替换回填用的求值器（公开的 sh-stem-eval，内含安全扫描）。
;;
;; 返回值
;; -----
;; list?
;; 展开后的字符串参数列表，保持原顺序；sh-cmd 的输出按空白分词后
;; 逐词并入。

(import (scheme base)
  (liii check)
  (liii gfsh eval)
  (liii gfsh eval expand)
  (liii gfsh state)
) ;import

(check-set-mode! 'report-failed)

;; 字面量字符串原样保留
(check (expand-arg-list '("a" "b" "c") sh-stem-eval) => '("a" "b" "c"))

;; 空列表返回空
(check (expand-arg-list '() sh-stem-eval) => '())

;; sh-ref 展开：先设变量再展开
(sh-var-set! "MYVAR" "value")
(check (expand-arg-list (list (list 'sh-ref "MYVAR")) sh-stem-eval)
  =>
  '("value")
) ;check

;; sh-concat 展开
(check (expand-arg-list (list (list 'sh-concat "a" "b" "c")) sh-stem-eval)
  =>
  '("abc")
) ;check

;; sh-cmd 命令替换按空白分词：用 echo 作子命令，ev 传入公开 sh-stem-eval
(check
  (expand-arg-list (list (list 'sh-cmd (list 'echo "x" "y" "z"))) sh-stem-eval)
  =>
  '("x" "y" "z")
) ;check

;; 混合字面量与命令替换
(check
  (expand-arg-list (list "head" (list 'sh-cmd (list 'echo "a b"))) sh-stem-eval)
  =>
  '("head" "a" "b")
) ;check

;; 复合词展开：含变量引用的 sh-concat 展开为单个参数，不分词
(sh-var-set! "GFSH_PARTS_VAR" "hello")
(check
  (expand-arg-list (list (list 'sh-concat "--pretty=" '(sh-ref "GFSH_PARTS_VAR") "!"))
    sh-stem-eval
  ) ;expand-arg-list
  =>

  '("--pretty=hello!")
) ;check
;; 复合词中相邻变量与字面量不串接成更长变量名
(check
  (expand-arg-list (list (list 'sh-concat '(sh-ref "GFSH_PARTS_VAR") "suffix"))
    sh-stem-eval
  ) ;expand-arg-list
  =>

  '("hellosuffix")
) ;check

;; 参数个数错误
(check-catch 'wrong-number-of-args (expand-arg-list '()))
(check-catch 'wrong-number-of-args (expand-arg-list '("a") sh-stem-eval #f))

(check-report)
