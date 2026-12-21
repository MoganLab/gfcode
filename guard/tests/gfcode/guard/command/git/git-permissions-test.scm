;; git-permissions
;; 根据解析结果产生写权限请求。switch / checkout 视为潜在工作树写入，
;; 只读子命令返回空列表；子命令动态或仓库定位失败标记 unknown-write-target。
;;
;; 语法
;; ----
;; (git-permissions parsed cwd)
;;
;; 参数
;; ----
;; parsed : list?
;; parse-git 返回的关联列表。
;;
;; cwd : string?
;; walker 提供的当前分析目录，用于解析 -C 相对路径与向上查找 .git。
;;
;; 返回值
;; ----
;; list?
;; 工作树写入返回工作树与 git 元数据两条 write 权限；只读子命令返回 '()；
;; 定位失败或子命令动态返回 unknown-write-target。

(import (scheme base)
  (liii check)
  (liii os)
  (liii path)
  (liii tempfile)
  (liii shutil)
  (gfcode guard types)
  (gfcode guard command git)
) ;import
(check-set-mode! 'report-failed)

(define (perm-path p)
  (sh-guard-permission-path p)
) ;define

(define (perm-kind p)
  (sh-guard-permission-kind p)
) ;define

(define (paths parsed cwd)
  (map perm-path (git-permissions parsed cwd))
) ;define

(define (contains? x lst)
  (and (pair? (member x lst)) #t)
) ;define

;; 普通仓库辅助：在 tmp 下创建普通 git 仓库结构（.git 目录）。
;; 返回 (work-tree . git-dir)，均为已 resolve 的字符串。

(define (make-normal-repo)
  (let ((tmp (make-temp-dir "gf-git-perm-normal-")))
    (let ((git-dir (path-join tmp ".git")))
      (path-mkdir git-dir #t)
      (path-write-text (path->string (path-join git-dir "HEAD"))
        "ref: refs/heads/main\n"
      ) ;path-write-text
      (cons (path->string (path-resolve tmp)) (path->string (path-resolve git-dir)))
    ) ;let
  ) ;let
) ;define

;; worktree 辅助：在 tmp 下创建 .git 文件指向独立 gitdir。

(define (make-worktree-repo)
  (let ((tmp (make-temp-dir "gf-git-perm-wt-")))
    (let ((real-gitdir (path-join tmp "real-git")) (wt (path-join tmp "wt")))
      (path-mkdir real-gitdir #t)
      (path-mkdir wt #t)
      (path-write-text (path->string (path-join wt ".git"))
        (string-append "gitdir: " (path->string real-gitdir) "\n")
      ) ;path-write-text
      (cons (path->string (path-resolve wt))
        (path->string (path-resolve real-gitdir))
      ) ;cons
    ) ;let
  ) ;let
) ;define

;; 非仓库辅助：在 tmp 下创建无 .git 的空目录。

(define (make-non-repo)
  (make-temp-dir "gf-git-perm-none-")
) ;define

;; 只读子命令：无写权限。
(check (git-permissions (parse-git '("status")) "/any") => '())
(check (git-permissions (parse-git '("log")) "/any") => '())
(check (git-permissions (parse-git '("diff")) "/any") => '())
(check (git-permissions (parse-git '("show")) "/any") => '())
(check (git-permissions (parse-git '("rev-parse" "HEAD")) "/any") => '())

;; switch 在普通仓库：工作树与 .git 各一条 write 权限。
(let* ((repo (make-normal-repo)) (wt (car repo)) (git-dir (cdr repo)))
  (let ((ps (paths (parse-git '("switch" "main")) wt)))
    (check (length ps) => 2)
    (check-true (contains? wt ps))
    (check-true (contains? git-dir ps))
  ) ;let
  (rmtree wt #t)
) ;let*

;; checkout 同样视为工作树写入。
(let* ((repo (make-normal-repo)) (wt (car repo)) (git-dir (cdr repo)))
  (let ((ps (paths (parse-git '("checkout" "main")) wt)))
    (check (length ps) => 2)
    (check-true (contains? wt ps))
    (check-true (contains? git-dir ps))
  ) ;let
  (rmtree wt #t)
) ;let*

;; 仓库子目录执行 switch：向上查找 .git，工作树为仓库根。
(let* ((repo (make-normal-repo))
       (wt (car repo))
       (git-dir (cdr repo))
       (sub (path->string (path-join (path wt) "src")))
      ) ;
  (path-mkdir sub #t)
  (let ((ps (paths (parse-git '("switch" "main")) sub)))
    (check (length ps) => 2)
    (check-true (contains? wt ps))
    (check-true (contains? git-dir ps))
  ) ;let
  (rmtree wt #t)
) ;let*

;; -C 指向仓库：从该目录定位工作树。
(let* ((repo (make-normal-repo)) (wt (car repo)) (git-dir (cdr repo)))
  (let ((ps (paths (parse-git (list "-C" wt "switch" "main")) "/unrelated")))
    (check (length ps) => 2)
    (check-true (contains? wt ps))
    (check-true (contains? git-dir ps))
  ) ;let
  (rmtree wt #t)
) ;let*

;; 连续 -C 定位仓库子目录后向上查找。
(let* ((repo (make-normal-repo))
       (wt (car repo))
       (git-dir (cdr repo))
       (sub (path->string (path-join (path wt) "src")))
      ) ;
  (path-mkdir sub #t)
  (let ((ps (paths (parse-git (list "-C" wt "-C" "src" "switch" "main")) "/unrelated"))
       ) ;
    (check (length ps) => 2)
    (check-true (contains? wt ps))
    (check-true (contains? git-dir ps))
  ) ;let
  (rmtree wt #t)
) ;let*

;; 独立 worktree：.git 文件指向外部 gitdir，工作树与 gitdir 分离。
(let* ((repo (make-worktree-repo)) (wt (car repo)) (git-dir (cdr repo)))
  (let ((ps (paths (parse-git '("switch" "main")) wt)))
    (check (length ps) => 2)
    (check-true (contains? wt ps))
    (check-true (contains? git-dir ps))
  ) ;let
  (rmtree wt #t)
) ;let*

;; 显式 --git-dir 与 --work-tree。
(let* ((repo (make-normal-repo)) (wt (car repo)) (git-dir (cdr repo)))
  (let ((ps (paths (parse-git (list "--git-dir" git-dir "--work-tree" wt "switch" "main"))
              "/unrelated"
            ) ;paths
        ) ;ps
       ) ;
    (check (length ps) => 2)
    (check-true (contains? wt ps))
    (check-true (contains? git-dir ps))
  ) ;let
  (rmtree wt #t)
) ;let*

;; 非仓库目录执行 switch：定位失败，unknown-write-target。
(let ((tmp (make-non-repo)))
  (let ((ps (git-permissions (parse-git '("switch" "main")) tmp)))
    (check (length ps) => 1)
    (check (perm-path (car ps)) => 'unknown-write-target)
  ) ;let
  (rmtree tmp #t)
) ;let

;; 子命令动态：unknown-write-target。
(let ((ps (git-permissions (parse-git '(#f "main")) "/any")))
  (check (length ps) => 1)
  (check (perm-path (car ps)) => 'unknown-write-target)
) ;let

;; -C 取值动态：目录不可定，unknown-write-target。
(let ((ps (git-permissions (parse-git '("-C" #f "switch" "main")) "/any")))
  (check (length ps) => 1)
  (check (perm-path (car ps)) => 'unknown-write-target)
) ;let

;; 分支名动态但工作树可定：仍产生工作树写权限。
(let* ((repo (make-normal-repo)) (wt (car repo)) (git-dir (cdr repo)))
  (let ((ps (paths (parse-git '("switch" #f)) wt)))
    (check (length ps) => 2)
    (check-true (contains? wt ps))
    (check-true (contains? git-dir ps))
  ) ;let
  (rmtree wt #t)
) ;let*

;; 无子命令：unknown-write-target。
(let ((ps (git-permissions (parse-git '()) "/any")))
  (check (length ps) => 1)
  (check (perm-path (car ps)) => 'unknown-write-target)
) ;let

;; 所有权限 kind 均为 write。
(let* ((repo (make-normal-repo)) (wt (car repo)))
  (let ((ps (git-permissions (parse-git '("switch" "main")) wt)))
    (check
      (every (lambda (p) (eq? (perm-kind p) 'write)) ps)
      =>
      #t
    ) ;check
  ) ;let
  (rmtree wt #t)
) ;let*

(check-report)
