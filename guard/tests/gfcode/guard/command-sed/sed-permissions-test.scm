;; sed-permissions
;; 根据解析结果产生写权限请求。
;;
;; 语法
;; ----
;; (sed-permissions parsed)
;;
;; 参数
;; ----
;; parsed : list?
;; parse-sed 返回的关联列表。
;;
;; 返回值
;; ----
;; list?
;; 普通读取返回空列表；就地修改返回 (write PATH) 请求，带备份后缀时
;; 额外包含备份文件；动态输入文件标记为 unknown-write-target。

(import (scheme base)
  (liii check)
  (gfcode guard command-sed)
) ;import
(check-set-mode! 'report-failed)

;; 普通读取：无写操作。
(check (sed-permissions (parse-sed '("s/a/b/" "a.txt"))) => '())
(check (sed-permissions (parse-sed '("-n" "1p" "a.txt"))) => '())
(check (sed-permissions (parse-sed '())) => '())

;; 就地修改单文件：一条写请求。
(check (sed-permissions (parse-sed '("-i" "s/a/b/" "a.txt")))
  =>
  '((write "a.txt"))
) ;check

;; 就地修改多文件：每个文件一条写请求。
(check (sed-permissions (parse-sed '("-i" "s/a/b/" "a.txt" "b.txt")))
  =>
  '((write "a.txt") (write "b.txt"))
) ;check

;; 带备份后缀：原文件 + 备份文件两条写请求。
(check (sed-permissions (parse-sed '("-i.bak" "s/a/b/" "a.txt")))
  =>
  '((write "a.txt") (write "a.txt.bak"))
) ;check

;; 长形式带后缀。
(check (sed-permissions (parse-sed '("--in-place=.bak" "s/a/b/" "a.txt")))
  =>
  '((write "a.txt") (write "a.txt.bak"))
) ;check

;; 动态输入文件：标记为 unknown-write-target。
(check (sed-permissions (parse-sed '("-i" "s/a/b/" #f)))
  =>
  '((write unknown-write-target))
) ;check

;; 就地修改但无输入文件：unknown-write-target（无意义的 stdin 就地修改）。
(check (sed-permissions (parse-sed '("-i" "s/a/b/")))
  =>
  '((write unknown-write-target))
) ;check

;; 裸 -i 无任何参数：unknown-write-target。
(check (sed-permissions (parse-sed '("-i")))
  =>
  '((write unknown-write-target))
) ;check

(check-report)
