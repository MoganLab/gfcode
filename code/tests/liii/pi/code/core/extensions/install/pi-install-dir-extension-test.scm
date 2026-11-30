;; pi-install-extension
;; 安装本地多文件扩展包（含 gfcode/<name>/index.scm 的目录）到扩展目录。
;;
;; 语法
;; ----
;; (pi-install-extension src-path . opts)
;;
;; 参数
;; ----
;; src-path : string
;; 本地扩展目录路径，须含 gfcode/<name>/index.scm。
;;
;; opts : list?
;; 可选关键字参数，支持 :local?、:force?、:agent-dir、:cwd 等。
;;
;; 返回值
;; ----
;; string
;; 安装后的扩展目录绝对路径。若源目录不含 gfcode/<name>/index.scm、目标已存在且未指定 :force?、或源与目标相同，则抛出 value-error。

(import (scheme base)
  (liii check)
  (liii path)
  (liii os)
  (liii string)
  (liii shutil)
  (liii pi code core extensions)
  (liii pi code core extensions loader)
  (liii pi code core extensions install)
) ;import

(check-set-mode! 'report-failed)

(let* ((temp-dir
         (path-join (path-temp-dir)
           (string-append "gf-install-dir-test-" (number->string (getpid)))
         ) ;path-join
       ) ;temp-dir
       (src-root (path-join temp-dir "src"))
       (pkg-dir (path-join src-root "gfcode" "simplify"))
       (agent-dir (path-join temp-dir "mock-agent"))
       (agent-dir-str (path->string agent-dir))
       (project-dir (path-join temp-dir "mock-project"))
       (project-dir-str (path->string project-dir))
       (index-scm (path-join pkg-dir "index.scm"))
       (helper-scm (path-join pkg-dir "helper.scm"))
      ) ;
  (when (path-exists? temp-dir)
    (rmtree (path->string temp-dir) #t)
  ) ;when
  (path-mkdir pkg-dir :parents #t :exist-ok #t)

  (path-write-text index-scm
    (string-append "(define-library (gfcode simplify index)\n"
      "  (import (scheme base) (gfcode simplify helper))\n"
      "  (export extension)\n" "  (begin\n"
      "    (define (extension api . opt) (cons 'simplify (helper-value)))\n"
      "  ) ;begin\n" ") ;define-library\n"
    ) ;string-append
  ) ;path-write-text
  (path-write-text helper-scm
    (string-append "(define-library (gfcode simplify helper)\n"
      "  (import (scheme base))\n" "  (export helper-value)\n" "  (begin\n"
      "    (define (helper-value) \"helper-loaded\")\n" "  ) ;begin\n"
      ") ;define-library\n"
    ) ;string-append
  ) ;path-write-text

  ;; 1. 全局目录安装
  (let ((installed (pi-install-extension (path->string src-root)
                     :local?    #f
                     :agent-dir agent-dir-str
                     :cwd       project-dir-str
                   ) ;pi-install-extension
        ) ;installed
       ) ;
    (check-true (string? installed))
    (check-true (path-dir? (path installed)))
    (check-true (path-exists? (path-join installed "index.scm")))
    (check-true (path-exists? (path-join installed "helper.scm")))
    (check (path-read-text (path-join installed "index.scm"))
      =>
      (path-read-text index-scm)
    ) ;check
    (let ((loaded (pi-load-extension (path-join installed "index.scm") (make-extension-api))
          ) ;loaded
         ) ;
      (check (cdr (assq 'status loaded)) => 'ok)
      (check (cdr (assq 'value loaded)) => (cons 'simplify "helper-loaded"))
    ) ;let

    ;; 2. 重复安装抛 value-error（目标已存在）
    (check-catch 'value-error
      (pi-install-extension (path->string src-root)
        :local?    #f
        :agent-dir agent-dir-str
        :cwd       project-dir-str
      ) ;pi-install-extension
    ) ;check-catch

    ;; 3. 修改源后 :force? 覆盖安装
    (path-write-text helper-scm
      (string-append "(define-library (gfcode simplify helper)\n"
        "  (import (scheme base))\n" "  (export helper-value)\n" "  (begin\n"
        "    (define (helper-value) \"helper-updated\")\n" "  ) ;begin\n"
        ") ;define-library\n"
      ) ;string-append
    ) ;path-write-text
    (let ((updated (pi-install-extension (path->string src-root)
                     :local?    #f
                     :force?    #t
                     :agent-dir agent-dir-str
                     :cwd       project-dir-str
                   ) ;pi-install-extension
          ) ;updated
         ) ;
      (check (path-read-text (path-join updated "helper.scm"))
        =>
        (path-read-text helper-scm)
      ) ;check
    ) ;let
  ) ;let

  ;; 4. 项目局部目录安装 (:local? #t)
  (let ((local-installed (pi-install-extension (path->string src-root)
                           :local?    #t
                           :agent-dir agent-dir-str
                           :cwd       project-dir-str
                         ) ;pi-install-extension
        ) ;local-installed
       ) ;
    (check-true (path-dir? (path local-installed)))
    (check (path-parent (path local-installed))
      =>
      (path-join project-dir ".gf" "gfcode")
    ) ;check
  ) ;let

  ;; 5. 错误校验
  ;; 目录不含 gfcode/<name>/index.scm
  (let ((bad-dir (path-join temp-dir "bad-src")))
    (path-mkdir bad-dir :parents #t :exist-ok #t)
    (path-write-text (path-join bad-dir "lonely.scm")
      "(define-library (gfcode lonely) (import (scheme base)) (export extension) (begin (define (extension api) #f)))\n"
    ) ;path-write-text
    (check-catch 'value-error
      (pi-install-extension (path->string bad-dir)
        :local?    #f
        :agent-dir agent-dir-str
        :cwd       project-dir-str
      ) ;pi-install-extension
    ) ;check-catch
  ) ;let

  ;; 源目录与目标相同（自覆盖）
  (let ((self-target (path-join project-dir ".gf" "gfcode" "simplify")))
    (check-catch 'value-error
      (pi-install-extension (path->string self-target)
        :local? #t
        :cwd    project-dir-str
        :force? #t
      ) ;pi-install-extension
    ) ;check-catch
  ) ;let

  (rmtree (path->string temp-dir) #t)
) ;let*

(check-report)
