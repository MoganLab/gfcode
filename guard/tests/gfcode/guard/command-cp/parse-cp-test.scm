;; parse-cp
;; 静态解析 cp 参数，识别目标目录、-T 标记与源文件列表。
;;
;; 语法
;; ----
;; (parse-cp argv)
;;
;; 参数
;; ----
;; argv : list?
;; 已静态展开的参数列表，动态参数以 #f 占位。
;;
;; 返回值
;; ----
;; 关联列表，含 target-directory、no-target?、sources 三个键。

(import (scheme base)
  (liii check)
  (gfcode guard command-cp)
) ;import
(check-set-mode! 'report-failed)

(define (ref parsed key)
  (cdr (assq key parsed))
) ;define

;; 单源单目的地：无目标目录、无 -T，源为 [SRC DEST]。
(let ((p (parse-cp '("a.txt" "b.txt"))))
  (check (ref p 'target-directory) => #f)
  (check (ref p 'no-target?) => #f)
  (check (ref p 'sources) => '("a.txt" "b.txt"))
) ;let

;; 多源单目录目的地。
(let ((p (parse-cp '("src1" "src2" "dest"))))
  (check (ref p 'sources) => '("src1" "src2" "dest"))
) ;let

;; -r 目录复制选项被跳过。
(let ((p (parse-cp '("-r" "src" "dest"))))
  (check (ref p 'sources) => '("src" "dest"))
) ;let

;; -a 归档选项被跳过。
(let ((p (parse-cp '("-a" "src" "dest"))))
  (check (ref p 'sources) => '("src" "dest"))
) ;let

;; -t DIR：目标目录。
(let ((p (parse-cp '("-t" "dest" "a" "b"))))
  (check (ref p 'target-directory) => "dest")
  (check (ref p 'sources) => '("a" "b"))
) ;let

;; --target-directory=DIR：长形式。
(let ((p (parse-cp '("--target-directory=dest" "a"))))
  (check (ref p 'target-directory) => "dest")
  (check (ref p 'sources) => '("a"))
) ;let

;; -T：no-target 标记。
(let ((p (parse-cp '("-T" "a" "b"))))
  (check (ref p 'no-target?) => #t)
  (check (ref p 'sources) => '("a" "b"))
) ;let

;; --no-target-directory：长形式。
(let ((p (parse-cp '("--no-target-directory" "a" "b"))))
  (check (ref p 'no-target?) => #t)
) ;let

;; -- 之后全为源。
(let ((p (parse-cp '("--" "a" "b" "dest"))))
  (check (ref p 'sources) => '("a" "b" "dest"))
) ;let

;; 合并短选项集群含 T（如 -rT）也设 no-target。
(let ((p (parse-cp '("-rT" "src" "dest"))))
  (check (ref p 'no-target?) => #t)
  (check (ref p 'sources) => '("src" "dest"))
) ;let

;; 动态参数（#f）作源，不崩溃。
(let ((p (parse-cp '("a" #f))))
  (check (ref p 'sources) => '("a" #f))
) ;let

(let ((p (parse-cp '(#f "b"))))
  (check (ref p 'sources) => '(#f "b"))
) ;let

;; -t 与 -r 组合。
(let ((p (parse-cp '("-r" "-t" "dest" "src1" "src2"))))
  (check (ref p 'target-directory) => "dest")
  (check (ref p 'sources) => '("src1" "src2"))
) ;let

(check-report)
