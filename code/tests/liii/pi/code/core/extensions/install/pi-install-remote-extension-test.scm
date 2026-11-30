;; pi-install-extension
;; 安装远程 git 仓库扩展包：浅克隆到临时目录后按包目录安装。
;;
;; 语法
;; ----
;; (pi-install-extension src-path . opts)
;;
;; 参数
;; ----
;; src-path : string
;; 远程 git 仓库 URL（http(s)://、git@host:path 或 *.git），须含 gfcode/<name>/index.scm。
;;
;; opts : list?
;; 可选关键字参数，支持 :local?、:force?、:agent-dir、:cwd 等。
;;
;; 返回值
;; ----
;; string
;; 安装后的扩展目录绝对路径。克隆失败、源不含 gfcode/<name>/index.scm、目标已存在且未指定 :force?、或源与目标相同，则抛出 value-error/install-error。

(import (scheme base)
  (liii check)
  (liii path)
  (liii os)
  (liii string)
  (liii subprocess)
  (liii either)
  (liii shutil)
  (liii pi code core extensions)
  (liii pi code core extensions loader)
  (liii pi code core extensions install)
  (liii pi code core failure)
) ;import

(check-set-mode! 'report-failed)

;; 用本地裸仓库模拟远程仓库，避免网络依赖。
(let* ((temp-dir
         (path-join (path-temp-dir)
           (string-append "gf-install-remote-test-" (number->string (getpid)))
         ) ;path-join
       ) ;temp-dir
       (work-dir (path-join temp-dir "work"))
       (bare-dir (path-join temp-dir "remote.git"))
       (work-dir-str (path->string work-dir))
       (bare-dir-str (path->string bare-dir))
       (agent-dir (path-join temp-dir "mock-agent"))
       (agent-dir-str (path->string agent-dir))
       (project-dir (path-join temp-dir "mock-project"))
       (project-dir-str (path->string project-dir))
      ) ;
  (when (path-exists? temp-dir)
    (rmtree (path->string temp-dir) #t)
  ) ;when
  (path-mkdir work-dir :parents #t :exist-ok #t)

  ;; 在 work-dir 中构造一个含 gfcode/simplify/index.scm 的真实仓库并提交
  (let ((pkg-dir (path-join work-dir "gfcode" "simplify")))
    (path-mkdir pkg-dir :parents #t :exist-ok #t)
    (path-write-text (path-join pkg-dir "index.scm")
      (string-append "(define-library (gfcode simplify index)\n"
        "  (import (scheme base))\n" "  (export extension)\n"
        "  (begin (define (extension api . opt) 'simplify))\n"
        ") ;define-library\n"
      ) ;string-append
    ) ;path-write-text
  ) ;let

  ;; git init / add / commit，然后克隆为裸仓库作为 "远程"
  (define (git-ok? args)
    (let ((res (run-either (cons "git" args)
                 :cwd     work-dir-str
                 :timeout 30
                 :stdout  'capture
                 :stderr  'capture
               ) ;run-either
          ) ;res
         ) ;
      (if (either-right? res)
        #t
        (error 'test-setup
          (string-append "git setup failed: " (pi-command-failure-detail (to-left res)))
        ) ;error
      ) ;if
    ) ;let
  ) ;define
  (git-ok? '("init"))
  (git-ok? '("config" "user.email" "test@gf.local"))
  (git-ok? '("config" "user.name" "gf-test"))
  (git-ok? '("add" "-A"))
  (git-ok? '("commit" "-m" "init"))
  (git-ok? (list "clone" "--bare" work-dir-str bare-dir-str))

  ;; 1. 远程安装成功（用 file:// 形式指向裸仓库）
  (let ((installed (pi-install-extension (string-append "file://" bare-dir-str)
                     :local?    #f
                     :agent-dir agent-dir-str
                     :cwd       project-dir-str
                   ) ;pi-install-extension
        ) ;installed
       ) ;
    (check-true (string? installed))
    (check-true (path-dir? (path installed)))
    (check-true (path-exists? (path-join installed "index.scm")))
    (let ((loaded (pi-load-extension (path-join installed "index.scm") (make-extension-api))
          ) ;loaded
         ) ;
      (check (cdr (assq 'status loaded)) => 'ok)
      (check (cdr (assq 'value loaded)) => 'simplify)
    ) ;let

    ;; 2. 重复远程安装抛 value-error（目标已存在）
    (check-catch 'value-error
      (pi-install-extension (string-append "file://" bare-dir-str)
        :local?    #f
        :agent-dir agent-dir-str
        :cwd       project-dir-str
      ) ;pi-install-extension
    ) ;check-catch

    ;; 3. :force? 覆盖远程安装
    (let ((updated (pi-install-extension (string-append "file://" bare-dir-str)
                     :local?    #f
                     :force?    #t
                     :agent-dir agent-dir-str
                     :cwd       project-dir-str
                   ) ;pi-install-extension
          ) ;updated
         ) ;
      (check-true (path-exists? (path-join updated "index.scm")))
    ) ;let
  ) ;let

  ;; 4. 克隆失败抛 install-error（指向不存在的仓库）
  (check-catch 'install-error
    (pi-install-extension (string-append "file://" (path->string (path-join temp-dir "no-such.git")))
      :local?    #f
      :agent-dir agent-dir-str
      :cwd       project-dir-str
    ) ;pi-install-extension
  ) ;check-catch

  (rmtree (path->string temp-dir) #t)
) ;let*

(check-report)
