;; rm-permissions
;; 根据解析结果产生写权限请求。rm 移除操作数对应的目录项，每个操作数
;; 产生一条 write 权限（entry?=#t：目录项变更，不跟随最终符号链接）。
;;
;; 语法
;; ----
;; (rm-permissions parsed)
;;
;; 参数
;; ----
;; parsed : list?
;; parse-rm 返回的关联列表。
;;
;; 返回值
;; ----
;; list?
;; 每个操作数一条 write 权限；动态路径标记为 unknown-write-target；
;; 无操作数时标记为 unknown-write-target。entry? 固定为 #t。

(import (scheme base)
  (liii check)
  (gfcode guard types)
  (gfcode guard command rm)
) ;import
(check-set-mode! 'report-failed)

(define (perm-path p)
  (sh-guard-permission-path p)
) ;define

(define (perm-kind p)
  (sh-guard-permission-kind p)
) ;define

;; 单个删除目标：一条权限。
(check
  (map perm-path (rm-permissions (parse-rm '("a.txt"))))
  =>
  '("a.txt")
) ;check

;; 多个删除目标：每条权限，自然顺序。
(check
  (map perm-path (rm-permissions (parse-rm '("a" "b" "c"))))
  =>
  '("a" "b" "c")
) ;check

;; 选项被跳过，操作数仍计入。
(check
  (map perm-path (rm-permissions (parse-rm '("-rf" "build"))))
  =>
  '("build")
) ;check

(check
  (map perm-path (rm-permissions (parse-rm '("-r" "a" "--" "b"))))
  =>
  '("a" "b")
) ;check

;; 删除工作区外路径：操作数照旧计入（裁决由 policy 完成）。
(check
  (map perm-path (rm-permissions (parse-rm '("../outside"))))
  =>
  '("../outside")
) ;check

;; 动态操作数：标记 unknown-write-target，静态操作数照旧。
(check
  (map perm-path (rm-permissions (parse-rm '(#f "a"))))
  =>
  '(unknown-write-target "a")
) ;check

(check
  (map perm-path (rm-permissions (parse-rm '("a" #f))))
  =>
  '("a" unknown-write-target)
) ;check

;; 无操作数：标记 unknown-write-target（fail-closed）。
(check (map perm-path (rm-permissions (parse-rm '())))
  =>
  '(unknown-write-target)
) ;check

;; 仅选项、无操作数：标记 unknown-write-target。
(check
  (map perm-path (rm-permissions (parse-rm '("-rf"))))
  =>
  '(unknown-write-target)
) ;check

;; 每条权限记录的 kind 均为 write。
(check
  (every (lambda (p) (eq? (perm-kind p) 'write))
    (rm-permissions (parse-rm '("a" "b" "c")))
  ) ;every
  =>
  #t
) ;check

;; rm 操作数为目录项变更（entry?=#t）：不跟随最终符号链接。
(check
  (every (lambda (p) (eq? (sh-guard-permission-entry? p) #t))
    (rm-permissions (parse-rm '("a" "b")))
  ) ;every
  =>
  #t
) ;check

;; 多操作数产生对应条数的权限。
(check
  (length (rm-permissions (parse-rm '("a" "b" "c"))))
  =>
  3
) ;check

(check-report)
