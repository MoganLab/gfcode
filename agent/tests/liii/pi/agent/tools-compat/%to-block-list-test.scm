;; %to-block-list
;; 将 content 转换为标准 pi-block 列表。
;;
;; 语法
;; ----
;; (%to-block-list c)
;;
;; 参数
;; ----
;; c : any?
;; vector、list 或 string。
;;
;; 返回值
;; ----
;; list?
;; 归一化后的块列表：块原样保留，字符串元素转文本块，
;; JSON/alist 元素尝试转块，不会混入裸字符串。

(import (scheme base)
  (liii check)
  (liii list)
  (liii pi ai message)
  (liii pi agent tools-compat)
) ;import

(check-set-mode! 'report-failed)

(let ((res (%to-block-list "hello")))
  (check (length res) => 1)
  (check-true (pi-text-block? (car res)))
  (check (pi-text-block-text (car res)) => "hello")
) ;let

;; 字符串列表：逐元素转文本块，产出全为块对象而非裸字符串
(let ((res (%to-block-list '("hello" "world"))))
  (check (length res) => 2)
  (check-true (every pi-text-block? res))
  (check (pi-text-block-text (car res)) => "hello")
  (check (pi-text-block-text (cadr res)) => "world")
) ;let

;; 向量中的字符串元素同样转文本块；块 record 原样保留
(let* ((blk (pi-text-block "kept")) (res (%to-block-list (vector "v-str" blk))))
  (check (length res) => 2)
  (check-true (every pi-block? res))
  (check (pi-text-block-text (car res)) => "v-str")
  (check (eq? (cadr res) blk) => #t)
) ;let*

(check-report)
