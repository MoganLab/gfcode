;; parse-touch
;; 静态解析 touch 参数，识别文件操作数、-h 与终止性选项。取值选项的值被
;; 跳过，不会误当成操作数。
;;
;; 语法
;; ----
;; (parse-touch argv)
;;
;; 参数
;; ----
;; argv : list?
;; 已静态展开的参数列表，动态参数以 #f 占位。
;;
;; 返回值
;; ----
;; 关联列表，含 operands（自然顺序）、no-dereference?、help?。
;; 以 - 开头的词按选项识别：-a/-c/-f/-h/-m 为无参数短选项，-d/-r/-t 为
;; 取值短选项（支持分离、粘连取值），对应长选项同理；-- 之后全为操作数；
;; 单独 - 表示标准输出关联的文件，计入操作数，由 touch-permissions 标为
;; unknown-write-target（fail-closed）。无法识别的短选项抛
;; sh-guard-analysis-error（fail-closed）。动态参数也算操作数。

(import (scheme base) (liii check) (gfcode guard command touch))
(check-set-mode! 'report-failed)

(define (ref parsed key)
  (cdr (assq key parsed))
) ;define

;; 单个操作数。
(let ((p (parse-touch '("a.txt"))))
  (check (ref p 'operands) => '("a.txt"))
  (check (ref p 'no-dereference?) => #f)
  (check (ref p 'help?) => #f)
) ;let

;; 多个操作数（自然顺序）。
(let ((p (parse-touch '("a" "b" "c"))))
  (check (ref p 'operands) => '("a" "b" "c"))
) ;let

;; 无参数短选项被跳过，操作数仍计入。
(let ((p (parse-touch '("-a" "-c" "f.txt"))))
  (check (ref p 'operands) => '("f.txt"))
  (check (ref p 'no-dereference?) => #f)
) ;let

;; -h 设置 no-dereference?。
(let ((p (parse-touch '("-h" "link"))))
  (check (ref p 'operands) => '("link"))
  (check (ref p 'no-dereference?) => #t)
) ;let

;; --no-dereference 长形式。
(let ((p (parse-touch '("--no-dereference" "link"))))
  (check (ref p 'no-dereference?) => #t)
) ;let

;; 短选项集群 -am 被跳过。
(let ((p (parse-touch '("-am" "a" "b"))))
  (check (ref p 'operands) => '("a" "b"))
  (check (ref p 'no-dereference?) => #f)
) ;let

;; 集群中含 h：-ch 设置 no-dereference?。
(let ((p (parse-touch '("-ch" "a"))))
  (check (ref p 'no-dereference?) => #t)
  (check (ref p 'operands) => '("a"))
) ;let

;; -d 分离取值：后续词是日期值，被跳过，不计入操作数。
(let ((p (parse-touch '("-d" "yesterday" "a.txt"))))
  (check (ref p 'operands) => '("a.txt"))
) ;let

;; -d 粘连取值：-dyesterday 整体是选项，后续词作操作数。
(let ((p (parse-touch '("-dyesterday" "a.txt"))))
  (check (ref p 'operands) => '("a.txt"))
) ;let

;; --date= 长形式取值。
(let ((p (parse-touch '("--date=2020-01-01" "a.txt"))))
  (check (ref p 'operands) => '("a.txt"))
) ;let

;; --date 分离取值。
(let ((p (parse-touch '("--date" "yesterday" "a.txt"))))
  (check (ref p 'operands) => '("a.txt"))
) ;let

;; -t 分离取值：时间戳被跳过。
(let ((p (parse-touch '("-t" "01011200" "a.txt"))))
  (check (ref p 'operands) => '("a.txt"))
) ;let

;; -r 分离取值：参考文件被跳过，不计入操作数。
(let ((p (parse-touch '("-r" "ref.txt" "a.txt"))))
  (check (ref p 'operands) => '("a.txt"))
) ;let

;; --reference= 长形式取值。
(let ((p (parse-touch '("--reference=ref.txt" "a.txt"))))
  (check (ref p 'operands) => '("a.txt"))
) ;let

;; --reference 分离取值。
(let ((p (parse-touch '("--reference" "ref.txt" "a.txt"))))
  (check (ref p 'operands) => '("a.txt"))
) ;let

;; -- 之后全为操作数（含以 - 开头的文件名）。
(let ((p (parse-touch '("--" "-r" "a"))))
  (check (ref p 'operands) => '("-r" "a"))
) ;let

;; 选项穿插操作数：操作数保持自然顺序。
(let ((p (parse-touch '("a" "-c" "b" "--" "c"))))
  (check (ref p 'operands) => '("a" "b" "c"))
) ;let

;; 单独 - 表示标准输出关联的文件，计入操作数（由 touch-permissions 标为
;; unknown-write-target）。
(let ((p (parse-touch '("-"))))
  (check (ref p 'operands) => '("-"))
) ;let

;; --time=atime 等长形式无参数选项。
(let ((p (parse-touch '("--time=atime" "a"))))
  (check (ref p 'operands) => '("a"))
) ;let

;; --help：不产生文件操作数。
(let ((p (parse-touch '("--help"))))
  (check (ref p 'operands) => '())
  (check (ref p 'help?) => #t)
) ;let

;; --version：标记 help?。
(let ((p (parse-touch '("--version"))))
  (check (ref p 'help?) => #t)
) ;let

;; 动态操作数以 #f 占位。
(let ((p (parse-touch '(#f "a"))))
  (check (ref p 'operands) => '(#f "a"))
) ;let

;; 动态日期值以 #f 占位时仍只跳过该值。
(let ((p (parse-touch '("-d" #f "a.txt"))))
  (check (ref p 'operands) => '("a.txt"))
) ;let

;; 无操作数。
(let ((p (parse-touch '())))
  (check (ref p 'operands) => '())
) ;let

;; 仅选项、无操作数。
(let ((p (parse-touch '("-a" "-c"))))
  (check (ref p 'operands) => '())
) ;let

;; 无法识别的短选项抛 analysis-error（fail-closed）。
(check-catch 'sh-guard-analysis-error (parse-touch '("-Z" "a")))

(check-report)
