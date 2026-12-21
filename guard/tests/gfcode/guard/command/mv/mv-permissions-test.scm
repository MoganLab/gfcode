;; mv-permissions
;; 根据解析结果产生写权限请求。mv 会移除原路径，源与目的地都属于写操作，
;; 各自产生一条 write 权限。只限制路径越界，不限制源文件的读取语义本身。
;;
;; 语法
;; ----
;; (mv-permissions parsed)
;;
;; 参数
;; ----
;; parsed : list?
;; parse-mv 返回的关联列表。
;;
;; 返回值
;; ----
;; list?
;; 每个源路径与目的地各一条 write 权限；动态路径标记为 unknown-write-target；
;; 单源无 -t、无 -T 缺目的地时标记为 unknown-write-target。
;; 开启 -b/--backup 时额外生成一条备份路径权限（dest 加后缀，默认 ~），
;; 备份路径不可定（dest 动态或单源缺目的地）时标记为 unknown-write-target。

(import (scheme base)
  (liii check)
  (gfcode guard types)
  (gfcode guard command mv)
) ;import
(check-set-mode! 'report-failed)

(define (perm-path p)
  (sh-guard-permission-path p)
) ;define

(define (perm-kind p)
  (sh-guard-permission-kind p)
) ;define

;; 工作区内重命名：源与目的地各一条权限。
(check
  (map perm-path (mv-permissions (parse-mv '("a.txt" "b.txt"))))
  =>
  '("b.txt" "a.txt")
) ;check

;; 移动到工作区外：目的地越界。
(check
  (map perm-path (mv-permissions (parse-mv '("a.txt" "../b.txt"))))
  =>
  '("../b.txt" "a.txt")
) ;check

;; 从工作区外移入：源越界。
(check
  (map perm-path (mv-permissions (parse-mv '("../a.txt" "b.txt"))))
  =>
  '("b.txt" "../a.txt")
) ;check

;; 两端都越界。
(check
  (map perm-path (mv-permissions (parse-mv '("../a.txt" "../b.txt"))))
  =>
  '("../b.txt" "../a.txt")
) ;check

;; 多源移动：末参数为目的地，其余为源（自然顺序）。
(check
  (map perm-path (mv-permissions (parse-mv '("a" "b" "c"))))
  =>
  '("c" "a" "b")
) ;check

;; 多源其一越界。
(check
  (map perm-path (mv-permissions (parse-mv '("a" "../b" "c"))))
  =>
  '("c" "a" "../b")
) ;check

;; -t 指定目标目录：写目标为该目录，源仍按原路径计（自然顺序）。
(check
  (map perm-path (mv-permissions (parse-mv '("-t" "../dest" "a" "b"))))
  =>
  '("../dest" "a" "b")
) ;check

(check
  (map perm-path (mv-permissions (parse-mv '("-vtout" "a"))))
  =>
  '("out" "a")
) ;check
(check
  (map perm-path (mv-permissions (parse-mv '("-vt" "../out" "a" "b"))))
  =>
  '("../out" "a" "b")
) ;check

;; -t=foo 粘连：目标为 =foo，源保留。
(check
  (map perm-path (mv-permissions (parse-mv '("-t=foo" "a"))))
  =>
  '("=foo" "a")
) ;check

;; -- 前后均有操作数：末参数为目的地。
(check
  (map perm-path (mv-permissions (parse-mv '("a" "--" "b" "dest"))))
  =>
  '("dest" "a" "b")
) ;check

;; --target-directory= 长形式。
(check
  (map perm-path (mv-permissions (parse-mv '("--target-directory=../dest" "a"))))
  =>
  '("../dest" "a")
) ;check

;; -T 末参数是普通文件目的地，源与目的地都计。
(check
  (map perm-path (mv-permissions (parse-mv '("-T" "a" "b"))))
  =>
  '("b" "a")
) ;check

;; 单独 - 作为源：仍是写操作。
(check
  (map perm-path (mv-permissions (parse-mv '("-" "dest"))))
  =>
  '("dest" "-")
) ;check

;; 动态目的地：unknown-write-target，源照旧。
(check
  (map perm-path (mv-permissions (parse-mv '("a" #f))))
  =>
  '(unknown-write-target "a")
) ;check

;; 动态源：源标记 unknown-write-target，目的地照旧。
(check
  (map perm-path (mv-permissions (parse-mv '(#f "b"))))
  =>
  '("b" unknown-write-target)
) ;check

;; 动态目标目录：目录不可定，源照旧。
(check
  (map perm-path (mv-permissions (parse-mv '("-t" #f "a"))))
  =>
  '(unknown-write-target "a")
) ;check

;; 仅一个源、无 -t、无 -T：缺目的地，不可定（源仍计入）。
(check
  (map perm-path (mv-permissions (parse-mv '("a"))))
  =>
  '(unknown-write-target "a")
) ;check

;; 无参数：不可定。
(let ((p (parse-mv '())))
  (check (map perm-path (mv-permissions p)) => '(unknown-write-target))
) ;let

;; 每条权限记录的 kind 均为 write。
(check
  (every (lambda (p) (eq? (perm-kind p) 'write))
    (mv-permissions (parse-mv '("a" "b" "dir/")))
  ) ;every
  =>
  #t
) ;check

;; 多源移动产生源数 + 1 条权限（目的地 + 各源）。
(check
  (length (mv-permissions (parse-mv '("a" "b" "c"))))
  =>
  3
) ;check

;; -b 备份：备份路径为 dest 加默认后缀 ~。
(check
  (map perm-path (mv-permissions (parse-mv '("-b" "a" "b"))))
  =>
  '("b~" "b" "a")
) ;check

;; -S 自定义后缀：备份路径为 dest 加后缀。
(check
  (map perm-path (mv-permissions (parse-mv '("-S" ".bak" "a" "b"))))
  =>
  '("b.bak" "b" "a")
) ;check

;; -S.bak 粘连形式。
(check
  (map perm-path (mv-permissions (parse-mv '("-S.bak" "a" "b"))))
  =>
  '("b.bak" "b" "a")
) ;check

;; --suffix=.bak 长形式。
(check
  (map perm-path (mv-permissions (parse-mv '("--suffix=.bak" "a" "b"))))
  =>
  '("b.bak" "b" "a")
) ;check

;; -t 与 -b 组合：备份路径为目标目录加后缀。
(check
  (map perm-path (mv-permissions (parse-mv '("-b" "-t" "../dest" "a" "b"))))
  =>
  '("../dest~" "../dest" "a" "b")
) ;check

;; 动态目的地加 -b：备份路径不可定。
(check
  (map perm-path (mv-permissions (parse-mv '("-b" "a" #f))))
  =>
  '(unknown-write-target unknown-write-target "a")
) ;check

(check-report)
