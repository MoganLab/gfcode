;; pi-install-extension
;; 安装本地单文件扩展到扩展目录。
;;
;; 语法
;; ----
;; (pi-install-extension src-path . opts)
;;
;; 参数
;; ----
;; src-path : string
;; 本地 .scm 扩展文件路径。
;;
;; opts : list?
;; 可选关键字参数，支持 :local?、:force?、:agent-dir、:cwd 等。
;;
;; 返回值
;; ----
;; string
;; 安装后的扩展文件绝对路径。若源文件不是 .scm 文件或不存在、目标已存在且未指定 :force?、或源与目标相同，则抛出 value-error。

(import (scheme base)
  (liii check)
  (liii path)
  (liii os)
  (liii shutil)
  (liii pi code core extensions)
  (liii pi code core extensions loader)
  (liii pi code core extensions install)
) ;import

(check-set-mode! 'report-failed)

(let* ((temp-dir
         (path-join (path-temp-dir)
           (string-append "gf-install-test-" (number->string (getpid)))
         ) ;path-join
       ) ;temp-dir
       (src-dir (path-join temp-dir "src"))
       (agent-dir (path-join temp-dir "mock-agent"))
       (agent-dir-str (path->string agent-dir))
       (project-dir (path-join temp-dir "mock-project"))
       (project-dir-str (path->string project-dir))
       (sample-scm (path-join src-dir "tps.scm"))
      ) ;
  (when (path-exists? temp-dir)
    (rmtree (path->string temp-dir) #t)
  ) ;when
  (path-mkdir src-dir :parents #t :exist-ok #t)

  (path-write-text sample-scm
    "(define-library (gfcode tps) (import (scheme base)) (export extension) (begin (define (extension api) \"tps-loaded\")))\n"
  ) ;path-write-text

  ;; 1. 全局安装（默认）
  (let ((installed (pi-install-extension (path->string sample-scm)
                     :local?    #f
                     :agent-dir agent-dir-str
                     :cwd       project-dir-str
                   ) ;pi-install-extension
        ) ;installed
       ) ;
    (check-true (string? installed))
    (check-true (path-exists? (path installed)))
    (check (path-read-text (path installed)) => (path-read-text sample-scm))
    (let ((loaded (pi-load-extension installed (make-extension-api))))
      (check (cdr (assq 'status loaded)) => 'ok)
      (check (cdr (assq 'value loaded)) => "tps-loaded")
    ) ;let

    ;; 2. 未加 :force? 时重复安装抛出 value-error
    (check-catch 'value-error
      (pi-install-extension (path->string sample-scm)
        :local?    #f
        :agent-dir agent-dir-str
        :cwd       project-dir-str
      ) ;pi-install-extension
    ) ;check-catch

    ;; 3. 指定 :force? #t 时覆盖安装成功
    (path-write-text sample-scm
      "(define-library (gfcode tps) (import (scheme base)) (export extension) (begin (define (extension api) \"tps-updated\")))\n"
    ) ;path-write-text
    (let ((updated (pi-install-extension (path->string sample-scm)
                     :local?    #f
                     :force?    #t
                     :agent-dir agent-dir-str
                     :cwd       project-dir-str
                   ) ;pi-install-extension
          ) ;updated
         ) ;
      (check (path-read-text (path updated)) => (path-read-text sample-scm))
      (let ((loaded (pi-load-extension updated (make-extension-api))))
        (check (cdr (assq 'status loaded)) => 'ok)
        (check (cdr (assq 'value loaded)) => "tps-updated")
      ) ;let
    ) ;let
  ) ;let

  ;; 4. 项目局部安装 (:local? #t)
  (let ((local-installed (pi-install-extension (path->string sample-scm)
                           :local?    #t
                           :agent-dir agent-dir-str
                           :cwd       project-dir-str
                         ) ;pi-install-extension
        ) ;local-installed
       ) ;
    (check-true (string? local-installed))
    (check-true (path-exists? (path local-installed)))
    (check (path-parent (path local-installed))
      =>
      (path-join project-dir ".gf" "gfcode")
    ) ;check
  ) ;let

  ;; 5. 错误校验
  (check-catch 'type-error (pi-install-extension 123))
  (check-catch 'value-error (pi-install-extension "not-scm.txt"))
  (check-catch 'value-error
    (pi-install-extension (path->string (path-join src-dir "not-found.scm")))
  ) ;check-catch
  (let ((installed-target (path-join project-dir ".gf" "gfcode" "tps.scm")))
    (check-catch 'value-error
      (pi-install-extension (path->string installed-target)
        :local? #t
        :cwd    project-dir-str
        :force? #t
      ) ;pi-install-extension
    ) ;check-catch
  ) ;let

  (rmtree (path->string temp-dir) #t)
) ;let*

(check-report)
