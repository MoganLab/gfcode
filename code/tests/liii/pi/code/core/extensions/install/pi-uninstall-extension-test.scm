;; pi-uninstall-extension
;; 从扩展目录卸载指定的单文件扩展。
;;
;; 语法
;; ----
;; (pi-uninstall-extension name-or-path . opts)
;;
;; 参数
;; ----
;; name-or-path : string
;; 扩展名或扩展文件路径。
;;
;; opts : list?
;; 可选关键字参数，支持 :local?、:agent-dir、:cwd 等。
;;
;; 返回值
;; ----
;; string
;; 被删除的扩展文件绝对路径。若扩展未安装或名称不合法，则抛出 value-error。

(import (scheme base)
  (liii check)
  (liii path)
  (liii os)
  (liii shutil)
  (liii pi code core extensions install)
) ;import

(check-set-mode! 'report-failed)

(let* ((temp-dir
         (path-join (path-temp-dir)
           (string-append "gf-uninstall-test-" (number->string (getpid)))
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

  ;; 1. 全局安装后按名称卸载
  (let ((installed (pi-install-extension (path->string sample-scm)
                     :local?    #f
                     :agent-dir agent-dir-str
                     :cwd       project-dir-str
                   ) ;pi-install-extension
        ) ;installed
       ) ;
    (check-true (path-exists? (path installed)))
    (let ((uninstalled (pi-uninstall-extension "tps"
                         :local?    #f
                         :agent-dir agent-dir-str
                         :cwd       project-dir-str
                       ) ;pi-uninstall-extension
          ) ;uninstalled
         ) ;
      (check uninstalled => installed)
      (check-false (path-exists? (path installed)))
    ) ;let

    ;; 再次卸载抛出 value-error（未安装）
    (check-catch 'value-error
      (pi-uninstall-extension "tps"
        :local?    #f
        :agent-dir agent-dir-str
        :cwd       project-dir-str
      ) ;pi-uninstall-extension
    ) ;check-catch
  ) ;let

  ;; 2. 全局安装后按带 .scm 后缀的文件名卸载
  (let ((installed (pi-install-extension (path->string sample-scm)
                     :local?    #f
                     :agent-dir agent-dir-str
                     :cwd       project-dir-str
                   ) ;pi-install-extension
        ) ;installed
       ) ;
    (check-true (path-exists? (path installed)))
    (let ((uninstalled (pi-uninstall-extension "tps.scm"
                         :local?    #f
                         :agent-dir agent-dir-str
                         :cwd       project-dir-str
                       ) ;pi-uninstall-extension
          ) ;uninstalled
         ) ;
      (check uninstalled => installed)
      (check-false (path-exists? (path installed)))
    ) ;let
  ) ;let

  ;; 3. 项目局部安装后卸载 (:local? #t)
  (let ((local-installed (pi-install-extension (path->string sample-scm)
                           :local?    #t
                           :agent-dir agent-dir-str
                           :cwd       project-dir-str
                         ) ;pi-install-extension
        ) ;local-installed
       ) ;
    (check-true (path-exists? (path local-installed)))
    (let ((uninstalled (pi-uninstall-extension "tps"
                         :local?    #t
                         :agent-dir agent-dir-str
                         :cwd       project-dir-str
                       ) ;pi-uninstall-extension
          ) ;uninstalled
         ) ;
      (check uninstalled => local-installed)
      (check-false (path-exists? (path local-installed)))
    ) ;let
  ) ;let

  ;; 4. 错误校验
  (check-catch 'type-error (pi-uninstall-extension 123))
  (check-catch 'value-error
    (pi-uninstall-extension "nonexistent-ext"
      :local?    #f
      :agent-dir agent-dir-str
      :cwd       project-dir-str
    ) ;pi-uninstall-extension
  ) ;check-catch
  (check-catch 'value-error
    (pi-uninstall-extension "invalid/name/with/slashes/../bad"
      :local?    #f
      :agent-dir agent-dir-str
      :cwd       project-dir-str
    ) ;pi-uninstall-extension
  ) ;check-catch

  (rmtree (path->string temp-dir) #t)
) ;let*

(check-report)
