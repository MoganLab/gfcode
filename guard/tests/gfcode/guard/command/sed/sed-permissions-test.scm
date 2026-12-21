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
;; 普通读取返回空列表；就地修改返回写权限请求，带备份后缀时
;; 额外包含备份文件；动态输入文件标记为 unknown-write-target。

(import (scheme base)
  (liii check)
  (gfcode guard types)
  (gfcode guard command sed)
) ;import
(check-set-mode! 'report-failed)

(define (perm-path p)
  (sh-guard-permission-path p)
) ;define

(define (paths perms)
  (map perm-path perms)
) ;define

;; 普通读取：无写操作。
(check
  (paths (sed-permissions (parse-sed '("s/a/b/" "a.txt"))))
  =>
  '()
) ;check
(check
  (paths (sed-permissions (parse-sed '("-n" "1p" "a.txt"))))
  =>
  '()
) ;check
(check (paths (sed-permissions (parse-sed '()))) => '())

;; 就地修改单文件：一条写请求。
(check
  (paths (sed-permissions (parse-sed '("-i" "s/a/b/" "a.txt"))))
  =>
  '("a.txt")
) ;check

;; 就地修改多文件：每个文件一条写请求。
(check
  (paths (sed-permissions (parse-sed '("-i" "s/a/b/" "a.txt" "b.txt"))))
  =>
  '("a.txt" "b.txt")
) ;check

;; 带备份后缀：原文件 + 备份文件两条写请求。
(check
  (paths (sed-permissions (parse-sed '("-i.bak" "s/a/b/" "a.txt"))))
  =>
  '("a.txt" "a.txt.bak")
) ;check

;; 长形式带后缀。
(check
  (paths (sed-permissions (parse-sed '("--in-place=.bak" "s/a/b/" "a.txt"))))
  =>
  '("a.txt" "a.txt.bak")
) ;check

;; 动态输入文件：标记为 unknown-write-target。
(check
  (paths (sed-permissions (parse-sed '("-i" "s/a/b/" #f))))
  =>
  '(unknown-write-target)
) ;check

;; 就地修改但无输入文件：unknown-write-target（无意义的 stdin 就地修改）。
(check
  (paths (sed-permissions (parse-sed '("-i" "s/a/b/"))))
  =>
  '(unknown-write-target)
) ;check

;; 裸 -i 无任何参数：unknown-write-target。
(check
  (paths (sed-permissions (parse-sed '("-i"))))
  =>
  '(unknown-write-target)
) ;check

;; 每条权限记录的 kind 均为 write。
(check
  (every (lambda (p) (eq? (sh-guard-permission-kind p) 'write))
    (sed-permissions (parse-sed '("-i" "s/a/b/" "a.txt" "b.txt")))
  ) ;every
  =>
  #t
) ;check

(check-report)
