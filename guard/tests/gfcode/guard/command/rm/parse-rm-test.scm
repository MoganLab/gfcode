;; parse-rm
;; 静态解析 rm 参数，识别删除目标操作数；选项被跳过。
;;
;; 语法
;; ----
;; (parse-rm argv)
;;
;; 参数
;; ----
;; argv : list?
;; 已静态展开的参数列表，动态参数以 #f 占位。
;;
;; 返回值
;; ----
;; 关联列表，含 operands 一个键，为删除目标（自然顺序）。
;; 以 - 开头的词当作通用选项跳过（-r/-f/-i/-v/--recursive 等），
;; -- 之后全为操作数，非字符串（动态词 #f）也算操作数。

(import (scheme base) (liii check) (gfcode guard command rm))
(check-set-mode! 'report-failed)

(define (ref parsed key)
  (cdr (assq key parsed))
) ;define

;; 单个删除目标。
(let ((p (parse-rm '("a.txt"))))
  (check (ref p 'operands) => '("a.txt"))
) ;let

;; 多个删除目标（自然顺序）。
(let ((p (parse-rm '("a" "b" "c"))))
  (check (ref p 'operands) => '("a" "b" "c"))
) ;let

;; -r/-f 选项被跳过。
(let ((p (parse-rm '("-rf" "build"))))
  (check (ref p 'operands) => '("build"))
) ;let

;; 合并短选项集群 -rfv 被跳过。
(let ((p (parse-rm '("-rfv" "a" "b"))))
  (check (ref p 'operands) => '("a" "b"))
) ;let

;; 长形式选项被跳过。
(let ((p (parse-rm '("--recursive" "--force" "build"))))
  (check (ref p 'operands) => '("build"))
) ;let

;; -- 之后全为操作数（含以 - 开头的词）。
(let ((p (parse-rm '("--" "-r" "a"))))
  (check (ref p 'operands) => '("-r" "a"))
) ;let

;; 选项穿插操作数：操作数保持自然顺序。
(let ((p (parse-rm '("a" "-f" "b" "--" "c"))))
  (check (ref p 'operands) => '("a" "b" "c"))
) ;let

;; 单独 - 视为选项被跳过（非文件操作数）。
(let ((p (parse-rm '("-"))))
  (check (ref p 'operands) => '())
) ;let

;; 动态操作数以 #f 占位。
(let ((p (parse-rm '(#f "a"))))
  (check (ref p 'operands) => '(#f "a"))
) ;let

;; 无操作数。
(let ((p (parse-rm '())))
  (check (ref p 'operands) => '())
) ;let

;; 仅选项、无操作数。
(let ((p (parse-rm '("-rf"))))
  (check (ref p 'operands) => '())
) ;let

(check-report)
