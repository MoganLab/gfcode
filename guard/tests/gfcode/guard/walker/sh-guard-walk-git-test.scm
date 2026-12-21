;; sh-guard-walk-git
;; git 命令自身写目标提取的集成测试。git switch / checkout 视为潜在工作树写入，
;; 只读子命令无写目标；git -C / --git-dir / --work-tree 影响工作树定位。
;;
;; 语法
;; ----
;; (sh-guard-walk ast (cwd "."))
;;
;; 参数
;; ----
;; ast : pair?
;; bash->sh-stem 产生的 sh-stem。
;;
;; cwd : string?
;; 可选工作目录，用于解析写目标与 git 工作树定位；缺省 "."。
;;
;; 返回值
;; ----
;; list?
;; git 工作树写入产生工作树与 .git 两条 invocation（write-target 为绝对路径）；
;; 只读子命令 write-target 为 #f；定位失败为 'unknown-write-target。

(import (scheme base)
  (liii check)
  (liii os)
  (liii path)
  (liii tempfile)
  (liii shutil)
  (liii gfsh parser)
  (gfcode guard walker)
) ;import
(check-set-mode! 'report-failed)

(define (field invocation key)
  (cdr (assq key invocation))
) ;define

(define (write-targets calls)
  (map (lambda (c) (field c 'write-target)) calls)
) ;define

;; 普通仓库辅助：返回 (work-tree . git-dir)，均为已 resolve 字符串。

(define (make-repo)
  (let ((tmp (make-temp-dir "gf-walk-git-")))
    (let ((git-dir (path-join tmp ".git")))
      (path-mkdir git-dir #t)
      (path-write-text (path->string (path-join git-dir "HEAD"))
        "ref: refs/heads/main\n"
      ) ;path-write-text
      (cons (path->string (path-resolve tmp)) (path->string (path-resolve git-dir)))
    ) ;let
  ) ;let
) ;define

;; 只读子命令：无写目标。
(let ((calls (sh-guard-walk (bash->sh-stem "git status") "/ws")))
  (check (length calls) => 1)
  (check (field (car calls) 'command) => "git")
  (check (field (car calls) 'write-target) => #f)
) ;let

(let ((calls (sh-guard-walk (bash->sh-stem "git log --oneline") "/ws")))
  (check (field (car calls) 'write-target) => #f)
) ;let

(let ((calls (sh-guard-walk (bash->sh-stem "git diff") "/ws")))
  (check (field (car calls) 'write-target) => #f)
) ;let

;; switch 在普通仓库：工作树与 .git 两条 invocation。
(let* ((repo (make-repo)) (wt (car repo)) (git-dir (cdr repo)))
  (let ((calls (sh-guard-walk (bash->sh-stem "git switch main") wt)))
    (check (length calls) => 2)
    (check-true (pair? (member wt (write-targets calls))))
    (check-true (pair? (member git-dir (write-targets calls))))
  ) ;let
  (rmtree wt #t)
) ;let*

;; checkout 同样视为工作树写入。
(let* ((repo (make-repo)) (wt (car repo)) (git-dir (cdr repo)))
  (let ((calls (sh-guard-walk (bash->sh-stem "git checkout main") wt)))
    (check (length calls) => 2)
    (check-true (pair? (member wt (write-targets calls))))
    (check-true (pair? (member git-dir (write-targets calls))))
  ) ;let
  (rmtree wt #t)
) ;let*

;; 仓库子目录执行 switch：向上查找，工作树为仓库根。
(let* ((repo (make-repo))
       (wt (car repo))
       (git-dir (cdr repo))
       (sub (path->string (path-join (path wt) "src")))
      ) ;
  (path-mkdir sub #t)
  (let ((calls (sh-guard-walk (bash->sh-stem "git switch main") sub)))
    (check (length calls) => 2)
    (check-true (pair? (member wt (write-targets calls))))
    (check-true (pair? (member git-dir (write-targets calls))))
  ) ;let
  (rmtree wt #t)
) ;let*

;; git -C 指向仓库：从该目录定位工作树。
(let* ((repo (make-repo)) (wt (car repo)) (git-dir (cdr repo)))
  (let ((calls (sh-guard-walk (bash->sh-stem (string-append "git -C " wt " switch main"))
                 "/unrelated"
               ) ;sh-guard-walk
        ) ;calls
       ) ;
    (check (length calls) => 2)
    (check-true (pair? (member wt (write-targets calls))))
    (check-true (pair? (member git-dir (write-targets calls))))
  ) ;let
  (rmtree wt #t)
) ;let*

;; 非仓库目录执行 switch：定位失败，unknown-write-target。
(let ((tmp (make-temp-dir "gf-walk-git-none-")))
  (let ((calls (sh-guard-walk (bash->sh-stem "git switch main") tmp)))
    (check (length calls) => 1)
    (check (field (car calls) 'write-target) => 'unknown-write-target)
  ) ;let
  (rmtree tmp #t)
) ;let

;; 分支名动态但工作树可定：仍产生工作树写目标。
(let* ((repo (make-repo)) (wt (car repo)) (git-dir (cdr repo)))
  (let ((calls (sh-guard-walk (bash->sh-stem "git switch $BRANCH") wt)))
    (check (length calls) => 2)
    (check-true (pair? (member wt (write-targets calls))))
    (check-true (pair? (member git-dir (write-targets calls))))
    (check (field (car calls) 'dynamic-args?) => #t)
  ) ;let
  (rmtree wt #t)
) ;let*

;; -C 取值动态：工作树不可定，unknown-write-target。
(let ((calls (sh-guard-walk (bash->sh-stem "git -C $DIR switch main") "/ws")))
  (check (length calls) => 1)
  (check (field (car calls) 'write-target) => 'unknown-write-target)
) ;let

;; 子命令动态：unknown-write-target。
(let ((calls (sh-guard-walk (bash->sh-stem "git $CMD") "/ws")))
  (check (length calls) => 1)
  (check (field (car calls) 'write-target) => 'unknown-write-target)
) ;let

;; git 写目标与重定向写目标同时存在：各成一条 invocation。
(let* ((repo (make-repo)) (wt (car repo)) (git-dir (cdr repo)))
  (let ((calls (sh-guard-walk (bash->sh-stem "git switch main 2> err.txt") wt)))
    (check (length calls) => 3)
    (check-true (pair? (member wt (write-targets calls))))
    (check-true (pair? (member git-dir (write-targets calls))))
    (check-true
      (pair?
        (member (path->string (path-join (path wt) "err.txt")) (write-targets calls))
      ) ;pair?
    ) ;check-true
  ) ;let
  (rmtree wt #t)
) ;let*

;; git 局部 -C 不影响后续命令的 cwd 跟踪。
(let* ((repo (make-repo)) (wt (car repo)) (git-dir (cdr repo)))
  (let ((calls (sh-guard-walk (bash->sh-stem (string-append "git -C " wt " switch main ; echo hi > out.txt"))
                 "/ws"
               ) ;sh-guard-walk
        ) ;calls
       ) ;
    ;; git 两条 + echo 重定向一条（相对 /ws，不受 git -C 影响）。
    (check (length calls) => 3)
    (check-true
      (pair?
        (member (path->string (path-join (path "/ws") "out.txt")) (write-targets calls))
      ) ;pair?
    ) ;check-true
  ) ;let
  (rmtree wt #t)
) ;let*

;; 命令路径带前缀仍按规范化名匹配。
(let* ((repo (make-repo)) (wt (car repo)))
  (let ((calls (sh-guard-walk (bash->sh-stem "/usr/bin/git switch main") wt)))
    (check (length calls) => 2)
  ) ;let
  (rmtree wt #t)
) ;let*

(check-report)
