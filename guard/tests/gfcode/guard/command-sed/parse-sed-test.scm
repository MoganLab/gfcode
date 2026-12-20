;; parse-sed
;; 静态解析 sed 参数，识别就地修改模式、备份后缀、脚本与输入文件。
;;
;; 语法
;; ----
;; (parse-sed argv)
;;
;; 参数
;; ----
;; argv : list?
;; 已静态展开的参数列表，静态参数为字符串，动态参数以 #f 占位。
;;
;; 返回值
;; ----
;; 关联列表，含 in-place?、backup-suffix、scripts、files 四个键。

(import (scheme base)
  (liii check)
  (gfcode guard command-sed)
) ;import
(check-set-mode! 'report-failed)

(define (ref parsed key)
  (cdr (assq key parsed))
) ;define

;; 无参数：非就地、无脚本、无文件。
(let ((p (parse-sed '())))
  (check (ref p 'in-place?) => #f)
  (check (ref p 'backup-suffix) => #f)
  (check (ref p 'scripts) => '())
  (check (ref p 'files) => '())
) ;let

;; 普通读取：脚本 + 文件，非就地。
(let ((p (parse-sed '("s/a/b/" "a.txt"))))
  (check (ref p 'in-place?) => #f)
  (check (ref p 'scripts) => '("s/a/b/"))
  (check (ref p 'files) => '("a.txt"))
) ;let

;; -n 静默读取：-n 不吃参数，后续词作脚本/文件。
(let ((p (parse-sed '("-n" "1p" "a.txt"))))
  (check (ref p 'in-place?) => #f)
  (check (ref p 'scripts) => '("1p"))
  (check (ref p 'files) => '("a.txt"))
) ;let

;; 裸 -i：就地修改无后缀，后续词作脚本/文件。
(let ((p (parse-sed '("-i" "s/a/b/" "a.txt"))))
  (check (ref p 'in-place?) => #t)
  (check (ref p 'backup-suffix) => #f)
  (check (ref p 'scripts) => '("s/a/b/"))
  (check (ref p 'files) => '("a.txt"))
) ;let

;; -i.bak：带后缀就地修改。
(let ((p (parse-sed '("-i.bak" "s/a/b/" "a.txt"))))
  (check (ref p 'in-place?) => #t)
  (check (ref p 'backup-suffix) => ".bak")
  (check (ref p 'files) => '("a.txt"))
) ;let

;; -ibak：后缀粘连（无点）。
(let ((p (parse-sed '("-ibak" "s/a/b/" "a.txt"))))
  (check (ref p 'in-place?) => #t)
  (check (ref p 'backup-suffix) => "bak")
) ;let

;; -i=.bak：GNU 风格等号后缀，等号被去掉。
(let ((p (parse-sed '("-i=.bak" "s/a/b/" "a.txt"))))
  (check (ref p 'in-place?) => #t)
  (check (ref p 'backup-suffix) => ".bak")
) ;let

;; --in-place：长形式无后缀。
(let ((p (parse-sed '("--in-place" "s/a/b/" "a.txt"))))
  (check (ref p 'in-place?) => #t)
  (check (ref p 'backup-suffix) => #f)
) ;let

;; --in-place=.bak：长形式带后缀。
(let ((p (parse-sed '("--in-place=.bak" "s/a/b/" "a.txt"))))
  (check (ref p 'in-place?) => #t)
  (check (ref p 'backup-suffix) => ".bak")
) ;let

;; -e 多脚本：多个 -e 取值都作脚本，其余作文件。
(let ((p (parse-sed '("-e" "s/a/b/" "-e" "s/c/d/" "a.txt" "b.txt"))))
  (check (ref p 'scripts) => '("s/a/b/" "s/c/d/"))
  (check (ref p 'files) => '("a.txt" "b.txt"))
) ;let

;; -e 粘连形式 -eSCRIPT。
(let ((p (parse-sed '("-es/a/b/" "a.txt"))))
  (check (ref p 'scripts) => '("s/a/b/"))
  (check (ref p 'files) => '("a.txt"))
) ;let

;; -f 脚本文件：取值作脚本。
(let ((p (parse-sed '("-f" "script.sed" "a.txt"))))
  (check (ref p 'scripts) => '("script.sed"))
  (check (ref p 'files) => '("a.txt"))
) ;let

;; -- 随后全为操作数：首个作脚本，其余作文件。
(let ((p (parse-sed '("--" "s/a/b/" "a.txt"))))
  (check (ref p 'scripts) => '("s/a/b/"))
  (check (ref p 'files) => '("a.txt"))
) ;let

;; -- 后多个文件，已有脚本时全部作文件。
(let ((p (parse-sed '("-e" "s/a/b/" "--" "x.txt" "y.txt"))))
  (check (ref p 'scripts) => '("s/a/b/"))
  (check (ref p 'files) => '("x.txt" "y.txt"))
) ;let

;; 合并短选项集群 -ni：含 i 即就地，后缀为空。
(let ((p (parse-sed '("-ni" "s/a/b/" "a.txt"))))
  (check (ref p 'in-place?) => #t)
  (check (ref p 'backup-suffix) => #f)
) ;let

;; -i 与 -e 组合：就地 + 多脚本 + 多文件。
(let ((p (parse-sed '("-i" "-e" "s/a/b/" "-e" "s/c/d/" "a.txt" "b.txt"))))
  (check (ref p 'in-place?) => #t)
  (check (ref p 'scripts) => '("s/a/b/" "s/c/d/"))
  (check (ref p 'files) => '("a.txt" "b.txt"))
) ;let

;; 动态参数（#f）作操作数，不崩溃。
(let ((p (parse-sed '("-i" "s/a/b/" #f))))
  (check (ref p 'in-place?) => #t)
  (check (ref p 'files) => '(#f))
) ;let

(let ((p (parse-sed '("-i" #f "a.txt"))))
  (check (ref p 'in-place?) => #t)
  (check (ref p 'scripts) => '(#f))
  (check (ref p 'files) => '("a.txt"))
) ;let

(check-report)
