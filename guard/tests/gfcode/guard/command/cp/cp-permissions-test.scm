;; cp-permissions
;; 根据解析结果产生写权限请求，只限制复制目的地。
;;
;; 语法
;; ----
;; (cp-permissions parsed)
;;
;; 参数
;; ----
;; parsed : list?
;; parse-cp 返回的关联列表。
;;
;; 返回值
;; ----
;; list?
;; 写目标为 -t 指定目录或末参数（多源）或 -T 文件目的地；
;; 动态目的地标记为 unknown-write-target；缺目的地时标记为 unknown-write-target。

(import (scheme base)
  (liii check)
  (gfcode guard types)
  (gfcode guard command cp)
) ;import
(check-set-mode! 'report-failed)

(define (perm-path p)
  (sh-guard-permission-path p)
) ;define

;; 工作区内单源复制：写目标为目的地。
(check
  (map perm-path (cp-permissions (parse-cp '("a.txt" "b.txt"))))
  =>
  '("b.txt")
) ;check

;; 从工作区外读取源、写入工作区内：写目标为 b.txt，源不限制。
(check
  (map perm-path (cp-permissions (parse-cp '("../a.txt" "b.txt"))))
  =>
  '("b.txt")
) ;check

;; 写入工作区外：写目标为 ../b.txt。
(check
  (map perm-path (cp-permissions (parse-cp '("a.txt" "../b.txt"))))
  =>
  '("../b.txt")
) ;check

;; -r 目录复制到工作区外。
(check
  (map perm-path (cp-permissions (parse-cp '("-r" "src" "../dest"))))
  =>
  '("../dest")
) ;check

;; 多源复制到工作区外。
(check
  (map perm-path (cp-permissions (parse-cp '("a" "b" "../dest"))))
  =>
  '("../dest")
) ;check

;; -t 指定目标目录。
(check
  (map perm-path (cp-permissions (parse-cp '("-t" "../dest" "a" "b"))))
  =>
  '("../dest")
) ;check

;; --target-directory= 长形式。
(check
  (map perm-path (cp-permissions (parse-cp '("--target-directory=../dest" "a"))))
  =>
  '("../dest")
) ;check

;; -T 末参数是普通文件目的地。
(check
  (map perm-path (cp-permissions (parse-cp '("-T" "a" "b"))))
  =>
  '("b")
) ;check

;; 动态目的地：unknown-write-target。
(check
  (map perm-path (cp-permissions (parse-cp '("a" #f))))
  =>
  '(unknown-write-target)
) ;check

;; 仅一个源、无 -t、无 -T：缺目的地，不可定。
(check
  (map perm-path (cp-permissions (parse-cp '("a"))))
  =>
  '(unknown-write-target)
) ;check

;; 无参数：不可定。
(let ((p (parse-cp '())))
  (check (map perm-path (cp-permissions p)) => '(unknown-write-target))
) ;let

;; 多源，末参数为目的地。
(check
  (map perm-path (cp-permissions (parse-cp '("a" "b" "c" "d"))))
  =>
  '("d")
) ;check

;; 每条权限记录的 kind 均为 write。
(check
  (every (lambda (p) (eq? (sh-guard-permission-kind p) 'write))
    (cp-permissions (parse-cp '("a" "b")))
  ) ;every
  =>
  #t
) ;check

(check-report)
