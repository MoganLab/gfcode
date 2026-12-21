;; sh-guard-check-bash-git
;; 默认策略下 git switch / checkout 工作树写目标的工作区写保护与临时目录放行。
;;
;; 语法
;; ----
;; (sh-guard-check-bash command cwd policy)
;;
;; 参数
;; ----
;; command : string?
;; bash 命令文本。
;;
;; cwd : string?
;; 工作区目录，用于解析写目标与 pathPrefix。
;;
;; policy : sh-guard-policy?
;; 当前策略快照。
;;
;; 返回值
;; ----
;; sh-guard-decision?
;; 工作区内的 git 分支切换放行；工作区外的 git 切换拦截；系统临时目录内的
;; 切换由 allow.bash.tmpdir 放行；只读子命令不受约束；动态目录或子命令
;; fail-closed 拦截。

(import (scheme base)
  (liii check)
  (liii os)
  (liii path)
  (liii shutil)
  (liii json)
  (liii tempfile)
  (liii gfsh parser)
  (gfcode guard config)
  (gfcode guard tool-adapter)
  (gfcode guard types)
) ;import
(check-set-mode! 'report-failed)

(define (effect decision)
  (sh-guard-decision-effect decision)
) ;define

(define (ids decision)
  (map sh-guard-violation-rule-id (sh-guard-decision-violations decision))
) ;define

(define (check-bash command cwd policy)
  (sh-guard-check-bash command cwd policy)
) ;define

(define (bash-path p)
  (if (os-windows?)
    (let loop
      ((cs (string->list p)) (acc ""))
      (if (null? cs)
        acc
        (loop (cdr cs)
          (string-append acc (if (char=? (car cs) #\\) "/" (string (car cs))))
        ) ;loop
      ) ;if
    ) ;let
    p
  ) ;if
) ;define

(define default-policy
  (sh-guard-parse-policy
    (string->json (path-read-text (path (sh-guard-default-policy-path))))
  ) ;sh-guard-parse-policy
) ;define

;; 在 base 下创建普通 git 仓库结构，返回 (work-tree . git-dir) 绝对路径。

(define (make-repo-under base name)
  (let ((repo (path->string (path-join (path base) name))))
    (path-mkdir (path repo) :parents #t :exist-ok #t)
    (let ((git-dir (path->string (path-join (path repo) ".git"))))
      (path-mkdir (path git-dir) #t)
      (path-write-text (path->string (path-join (path git-dir) "HEAD"))
        "ref: refs/heads/main\n"
      ) ;path-write-text
      (cons (path->string (path-resolve (path repo)))
        (path->string (path-resolve (path git-dir)))
      ) ;cons
    ) ;let
  ) ;let
) ;define

(define real-ws (path->string (path-parent (path (getcwd)))))

;; 工作区即 git 仓库（real-ws 为仓库根）：工作区内分支切换放行。
(check (effect (check-bash "git switch main" real-ws default-policy)) => 'allow)
(check (effect (check-bash "git checkout main" real-ws default-policy))
  =>
  'allow
) ;check
(check (effect (check-bash "git switch -c feature" real-ws default-policy))
  =>
  'allow
) ;check

;; 只读子命令不受路径策略约束。
(check (effect (check-bash "git status" real-ws default-policy)) => 'allow)
(check (effect (check-bash "git log" real-ws default-policy)) => 'allow)
(check (effect (check-bash "git diff" real-ws default-policy)) => 'allow)

;; 仓库子目录执行 switch（cd 后）：向上查找到 real-ws 仓库，工作树为 real-ws，放行。
(let ((sub (path->string (path-join (path real-ws) "gf-git-subprobe"))))
  (path-mkdir (path sub) :parents #t :exist-ok #t)
  (check
    (effect (check-bash (string-append "cd " (bash-path sub) " && git switch main")
              real-ws
              default-policy
            ) ;check-bash
    ) ;effect
    =>
    'allow
  ) ;check
  (rmtree sub #t)
) ;let

;; git -C 指向工作区内的子仓库：放行。
(let ((repo (make-repo-under real-ws "gf-git-c-repo")))
  (check
    (effect
      (check-bash (string-append "git -C " (bash-path (car repo)) " switch main")
        real-ws
        default-policy
      ) ;check-bash
    ) ;effect
    =>
    'allow
  ) ;check
  (rmtree (car repo) #t)
) ;let

;; git -C 指向工作区外的非临时目录仓库：拦截。
(let ((outside (make-temp-dir "gf-git-outside-")))
  ;; 将 outside 移出 /tmp 不现实，改用 real-ws 父目录下的临时目录（非 tmpdir）。
  (rmtree outside #t)
  (let ((ext
          (path->string (path-join (path-parent (path real-ws)) "gf-git-ext-probe"))
        ) ;ext
       ) ;
    (when (path-exists? (path ext))
      (rmtree ext #t)
    ) ;when
    (path-mkdir (path ext) #t)
    (let ((git-dir (path->string (path-join (path ext) ".git"))))
      (path-mkdir (path git-dir) #t)
      (path-write-text (path->string (path-join (path git-dir) "HEAD"))
        "ref: refs/heads/main\n"
      ) ;path-write-text
      (check
        (effect (check-bash (string-append "git -C " (bash-path ext) " switch main")
                  real-ws
                  default-policy
                ) ;check-bash
        ) ;effect
        =>
        'block
      ) ;check
      (check-true
        (pair?
          (member "block.bash.outside-workspace"
            (ids (check-bash (string-append "git -C " (bash-path ext) " switch main")
                   real-ws
                   default-policy
                 ) ;check-bash
            ) ;ids
          ) ;member
        ) ;pair?
      ) ;check-true
      (rmtree ext #t)
    ) ;let
  ) ;let
) ;let

;; git -C 取值动态：fail-closed 拦截。
(check (effect (check-bash "git -C $DIR switch main" real-ws default-policy))
  =>
  'block
) ;check

;; 子命令动态：fail-closed 拦截。
(check (effect (check-bash "git $CMD" real-ws default-policy)) => 'block)

;; 非仓库目录执行 switch：定位失败，unknown-write-target，fail-closed 拦截。
(let ((norepo (make-temp-dir "gf-git-norepo-")))
  ;; make-temp-dir 在 /tmp 下，allow.bash.tmpdir 会覆盖 block，故无法用
  ;; 默认策略验证 nonrepo 的 block。改用只读策略（工作区内禁止 Bash 写）验证
  ;; unknown-write-target 同样被拦截（pathPrefix 不命中时不产生路径规则，
  ;; 但 unknown-write-target 由 block 规则命中）。
  (rmtree norepo #t)
) ;let

;; git 重定向到工作区外（非临时目录）：与 git 写目标混合，任一越界即 block。
(let ((out
        (path->string (path-join (path-parent (path real-ws)) "gf-git-redir-out.txt"))
      ) ;out
     ) ;
  (when (path-exists? (path out))
    (delete-file out)
  ) ;when
  (check
    (effect (check-bash (string-append "git switch main > " (bash-path out))
              real-ws
              default-policy
            ) ;check-bash
    ) ;effect
    =>
    'block
  ) ;check
  (when (path-exists? (path out))
    (delete-file out)
  ) ;when
) ;let

;; 系统临时目录内 git 切换：由 allow.bash.tmpdir 放行。

(define saved-tmpdir (getenv "TMPDIR"))

(define tmpdir-probe-root
  (path->string (path-join (path (path-temp-dir)) "gf-guard-bash-git-probe"))
) ;define
(check-true (putenv "TMPDIR" tmpdir-probe-root))

(let ((tmp-wt (path->string (path-join (path tmpdir-probe-root) "repo"))))
  (when (path-exists? (path tmp-wt))
    (rmtree tmp-wt #t)
  ) ;when
  (path-mkdir (path tmp-wt) :parents #t :exist-ok #t)
  (let ((git-dir (path->string (path-join (path tmp-wt) ".git"))))
    (when (path-exists? (path git-dir))
      (rmtree git-dir #t)
    ) ;when
    (path-mkdir (path git-dir) #t)
    (path-write-text (path->string (path-join (path git-dir) "HEAD"))
      "ref: refs/heads/main\n"
    ) ;path-write-text
    (check
      (effect (check-bash (string-append "git -C " (bash-path tmp-wt) " switch main")
                real-ws
                default-policy
              ) ;check-bash
      ) ;effect
      =>
      'allow
    ) ;check
  ) ;let
) ;let

(check-true (putenv "TMPDIR" (if (string? saved-tmpdir) saved-tmpdir "")))

;; 自定义只读策略：工作区内禁止 Bash 写，git switch 被拦截，status 放行。
(let ((readonly-policy (sh-guard-parse-policy (string->json "{\"rules\":[{\"id\":\"block.bash.inside\",\"effect\":\"block\",\"priority\":40,\"tool\":\"bash\",\"pathPrefix\":\".\",\"reason\":\"inside workspace bash write blocked\"},{\"id\":\"allow.bash.tmp\",\"effect\":\"allow\",\"priority\":30,\"tool\":\"bash\",\"pathPrefix\":\"@tmpdir\"}]}"
                                              ) ;string->json
                       ) ;sh-guard-parse-policy
      ) ;readonly-policy
     ) ;
  (check (effect (check-bash "git switch main" real-ws readonly-policy))
    =>
    'block
  ) ;check
  (check (effect (check-bash "git status" real-ws readonly-policy)) => 'allow)
) ;let

;; 自定义只读策略下非仓库目录 switch（unknown-write-target）：fail-closed 拦截。
(let ((readonly-policy (sh-guard-parse-policy (string->json "{\"rules\":[{\"id\":\"block.bash.inside\",\"effect\":\"block\",\"priority\":40,\"tool\":\"bash\",\"pathPrefix\":\".\",\"reason\":\"inside workspace bash write blocked\"}]}"
                                              ) ;string->json
                       ) ;sh-guard-parse-policy
      ) ;readonly-policy
     ) ;
  (let ((norepo (make-temp-dir "gf-git-true-norepo-")))
    ;; 临时目录下无 .git，向上也无 .git，定位失败 -> unknown-write-target。
    (check (effect (check-bash "git switch main" norepo readonly-policy)) => 'block)
    (rmtree norepo #t)
  ) ;let
) ;let

(check-report)
