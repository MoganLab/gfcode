;; find-permissions
;; 根据解析结果产生 find 自身的写权限请求（-delete 删除范围与文件输出目标）。
;;
;; 语法
;; ----
;; (find-permissions parsed)
;;
;; 参数
;; ----
;; parsed : list?
;; parse-find 返回的关联列表。
;;
;; 返回值
;; ----
;; list?
;; sh-guard-permission 列表。只读查询返回空列表；-delete 按搜索起点产生
;; entry?=#t 的写权限（-H/-L 链接模式下为 unknown-write-target）；
;; 文件输出选项产生 entry?=#f 的写权限，/dev/stdout 等不产生文件写权限。

(import (scheme base)
  (liii check)
  (gfcode guard types)
  (gfcode guard command find)
) ;import
(check-set-mode! 'report-failed)

(define (paths perms)
  (map sh-guard-permission-path perms)
) ;define

(define (kinds perms)
  (map sh-guard-permission-kind perms)
) ;define

(check (find-permissions (parse-find '("." "-name" "*.scm"))) => '())
(check (find-permissions (parse-find '("src" "-print"))) => '())
(check
  (paths (find-permissions (parse-find '("src" "-delete"))))
  =>
  '("src")
) ;check
(check
  (map sh-guard-permission-entry?
    (find-permissions (parse-find '("src" "-delete")))
  ) ;map
  =>
  '(#t)
) ;check
(check
  (paths (find-permissions (parse-find '("a" "b" "-delete"))))
  =>
  '("a" "b")
) ;check

;; 非默认 -P 链接模式下 -delete 可能经链接触达外部，保守标为 unknown。
(check
  (paths (find-permissions (parse-find '("-L" "src" "-delete"))))
  =>
  '(unknown-write-target)
) ;check
(check
  (paths (find-permissions (parse-find '("-H" "src" "-delete"))))
  =>
  '(unknown-write-target)
) ;check

(check
  (paths (find-permissions (parse-find '("." "-fprint" "out.txt"))))
  =>
  '("out.txt")
) ;check
(check
  (paths (find-permissions (parse-find '("." "-fprint" "/dev/stdout" "-fprint"
                                         "/dev/stderr"))
         ) ;find-permissions
  ) ;paths
  =>
  '()
) ;check
(check
  (paths (find-permissions (parse-find '("." "-fprint" #f))))
  =>
  '(unknown-write-target)
) ;check

(let ((perms (find-permissions (parse-find '("src" "-delete" "-fprint" "../out")))))
  (check (paths perms) => '("src" "../out"))
  (check (kinds perms) => '(write write))
) ;let

(check-report)
