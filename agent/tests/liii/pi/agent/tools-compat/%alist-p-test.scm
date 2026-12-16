;; %alist?
;; 判断对象是否为可安全传给 assoc 的关联列表形状。
;;
;; 语法
;; ----
;; (%alist? x)
;;
;; 参数
;; ----
;; x : any?
;; 待判断的对象。
;;
;; 返回值
;; ----
;; boolean?
;; x 是「元素全为 pair 的真列表」时返回 #t，否则返回 #f。s7 的 assoc
;; 对 (1 2)、("a" "b")、点对等形状会抛 type-error，调用方应先用本谓词
;; 校验再取键值。

(import (liii check) (liii pi agent tools-compat))

(check-set-mode! 'report-failed)

;; 1. 常规 alist（符号键 / 字符串键 / 列表元素 / 空列表）均为 #t
(check-true (%alist? '((type . "text"))))
(check-true (%alist? '(("type" . "text"))))
(check-true (%alist? '((type . "text") ("text" . "hi"))))
(check-true (%alist? '((content "hello"))))
(check-true (%alist? '()))

;; 2. 非 alist 的 pair：assoc 会抛 type-error 的形状必须为 #f
(check-false (%alist? '(1 2)))
(check-false (%alist? '("a" "b")))
(check-false (%alist? (cons "a" "b")))
(check-false (%alist? '((type . "text") 5)))

;; 3. 非 list 形状
(check-false (%alist? "foo"))
(check-false (%alist? #f))
(check-false (%alist? #(1 2)))
(check-false (%alist? 42))

(check-report)
