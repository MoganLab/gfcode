;; parse-mv
;; 静态解析 mv 参数，识别目标目录、-T 标记与源文件列表。
;;
;; 语法
;; ----
;; (parse-mv argv)
;;
;; 参数
;; ----
;; argv : list?
;; 已静态展开的参数列表，动态参数以 #f 占位。
;;
;; 返回值
;; ----
;; 关联列表，含 target-directory、target-given?、no-target?、sources、
;; backup?、suffix 六个键。backup? 为 -b/--backup 是否开启，suffix 为
;; -S/--suffix 指定的后缀（缺省 #f，权限计算时回退 ~）。

(import (scheme base) (liii check) (gfcode guard command mv))
(check-set-mode! 'report-failed)

(define (ref parsed key)
  (cdr (assq key parsed))
) ;define

;; 单源单目的地：无目标目录、无 -T，源为 [SRC DEST]。
(let ((p (parse-mv '("a.txt" "b.txt"))))
  (check (ref p 'target-directory) => #f)
  (check (ref p 'target-given?) => #f)
  (check (ref p 'no-target?) => #f)
  (check (ref p 'sources) => '("a.txt" "b.txt"))
) ;let

;; 多源单目的地。
(let ((p (parse-mv '("src1" "src2" "dest"))))
  (check (ref p 'sources) => '("src1" "src2" "dest"))
) ;let

;; -f 覆盖选项被跳过。
(let ((p (parse-mv '("-f" "src" "dest"))))
  (check (ref p 'sources) => '("src" "dest"))
) ;let

;; -i 交互选项被跳过（mv 的 -i 不表示就地修改写目标）。
(let ((p (parse-mv '("-i" "src" "dest"))))
  (check (ref p 'sources) => '("src" "dest"))
) ;let

;; -t DIR：目标目录。
(let ((p (parse-mv '("-t" "dest" "a" "b"))))
  (check (ref p 'target-directory) => "dest")
  (check (ref p 'sources) => '("a" "b"))
) ;let

;; -tDIR 粘连短选项形式。
(let ((p (parse-mv '("-tdest" "a" "b"))))
  (check (ref p 'target-directory) => "dest")
  (check (ref p 'sources) => '("a" "b"))
) ;let

(let ((p (parse-mv '("-vtoutT" "a"))))
  (check (ref p 'target-directory) => "outT")
  (check (ref p 'target-given?) => #t)
  (check (ref p 'no-target?) => #f)
  (check (ref p 'sources) => '("a"))
) ;let

(let ((p (parse-mv '("-fvt" "out" "a" "b"))))
  (check (ref p 'target-directory) => "out")
  (check (ref p 'sources) => '("a" "b"))
) ;let

;; -t=foo 粘连短选项：等号属参数一部分，不消费下一个操作数。
(let ((p (parse-mv '("-t=foo" "a" "b"))))
  (check (ref p 'target-directory) => "=foo")
  (check (ref p 'target-given?) => #t)
  (check (ref p 'sources) => '("a" "b"))
) ;let

;; --target-directory=DIR：长形式。
(let ((p (parse-mv '("--target-directory=dest" "a"))))
  (check (ref p 'target-directory) => "dest")
  (check (ref p 'sources) => '("a"))
) ;let

;; --target-directory DIR：长形式带独立取值。
(let ((p (parse-mv '("--target-directory" "dest" "a"))))
  (check (ref p 'target-directory) => "dest")
  (check (ref p 'sources) => '("a"))
) ;let

;; -T：no-target 标记。
(let ((p (parse-mv '("-T" "a" "b"))))
  (check (ref p 'no-target?) => #t)
  (check (ref p 'sources) => '("a" "b"))
) ;let

;; --no-target-directory：长形式。
(let ((p (parse-mv '("--no-target-directory" "a" "b"))))
  (check (ref p 'no-target?) => #t)
) ;let

;; -- 之后全为源。
(let ((p (parse-mv '("--" "a" "b" "dest"))))
  (check (ref p 'sources) => '("a" "b" "dest"))
) ;let

;; -- 前后均有操作数：保持自然顺序。
(let ((p (parse-mv '("a" "--" "b" "dest"))))
  (check (ref p 'sources) => '("a" "b" "dest"))
) ;let

;; -- 前有多个操作数。
(let ((p (parse-mv '("a" "b" "--" "c" "dest"))))
  (check (ref p 'sources) => '("a" "b" "c" "dest"))
) ;let

;; 合并短选项集群含 T（如 -fT）也设 no-target。
(let ((p (parse-mv '("-fT" "src" "dest"))))
  (check (ref p 'no-target?) => #t)
  (check (ref p 'sources) => '("src" "dest"))
) ;let

;; 单独 - 是合法文件名操作数，不当作选项跳过。
(let ((p (parse-mv '("-" "dest"))))
  (check (ref p 'sources) => '("-" "dest"))
) ;let

(let ((p (parse-mv '("src" "-"))))
  (check (ref p 'sources) => '("src" "-"))
) ;let

;; 合并短选项集群不含 T（如 -fi）不设 no-target。
(let ((p (parse-mv '("-fi" "src" "dest"))))
  (check (ref p 'no-target?) => #f)
  (check (ref p 'sources) => '("src" "dest"))
) ;let

;; 动态参数（#f）作源，不崩溃。
(let ((p (parse-mv '("a" #f))))
  (check (ref p 'sources) => '("a" #f))
) ;let

(let ((p (parse-mv '(#f "b"))))
  (check (ref p 'sources) => '(#f "b"))
) ;let

;; -t 与 -f 组合。
(let ((p (parse-mv '("-f" "-t" "dest" "src1" "src2"))))
  (check (ref p 'target-directory) => "dest")
  (check (ref p 'sources) => '("src1" "src2"))
) ;let

;; 无参数：目标目录与源都为空。
(let ((p (parse-mv '())))
  (check (ref p 'target-directory) => #f)
  (check (ref p 'target-given?) => #f)
  (check (ref p 'no-target?) => #f)
  (check (ref p 'sources) => '())
) ;let

;; -t 缺少取值：目标目录已给定但不可定，源照旧。
(let ((p (parse-mv '("-t"))))
  (check (ref p 'target-directory) => #f)
  (check (ref p 'target-given?) => #t)
  (check (ref p 'sources) => '())
) ;let

;; -t 后跟动态参数（#f）：目录已给定但不可定。
(let ((p (parse-mv '("-t" #f "a"))))
  (check (ref p 'target-directory) => #f)
  (check (ref p 'target-given?) => #t)
  (check (ref p 'sources) => '("a"))
) ;let

;; -b 开启备份模式。
(let ((p (parse-mv '("-b" "a" "b"))))
  (check (ref p 'backup?) => #t)
  (check (ref p 'sources) => '("a" "b"))
) ;let

;; --backup 长形式。
(let ((p (parse-mv '("--backup" "a" "b"))))
  (check (ref p 'backup?) => #t)
) ;let

;; --backup=numbered 也开启备份。
(let ((p (parse-mv '("--backup=numbered" "a" "b"))))
  (check (ref p 'backup?) => #t)
) ;let

;; -S SUFFIX 独立取值：suffix 记录，不当作源。
(let ((p (parse-mv '("-S" ".bak" "a" "b"))))
  (check (ref p 'backup?) => #t)
  (check (ref p 'suffix) => ".bak")
  (check (ref p 'sources) => '("a" "b"))
) ;let

;; -S.bak 粘连短选项。
(let ((p (parse-mv '("-S.bak" "a" "b"))))
  (check (ref p 'backup?) => #t)
  (check (ref p 'suffix) => ".bak")
  (check (ref p 'sources) => '("a" "b"))
) ;let

;; --suffix=SUFFIX 长形式。
(let ((p (parse-mv '("--suffix=.bak" "a" "b"))))
  (check (ref p 'backup?) => #t)
  (check (ref p 'suffix) => ".bak")
) ;let

;; --suffix SUFFIX 长形式独立取值。
(let ((p (parse-mv '("--suffix" ".bak" "a"))))
  (check (ref p 'suffix) => ".bak")
  (check (ref p 'sources) => '("a"))
) ;let

;; 合并短选项集群含 b（如 -fb）也开启备份。
(let ((p (parse-mv '("-fb" "src" "dest"))))
  (check (ref p 'backup?) => #t)
  (check (ref p 'sources) => '("src" "dest"))
) ;let

(check-report)
