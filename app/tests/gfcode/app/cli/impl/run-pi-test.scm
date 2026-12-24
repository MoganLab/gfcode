;; run-pi
;; Pi 命令行入口：剥离命令前缀后分发 install/config/auth/login 与主流程。
;;
;; 语法
;; ----
;; (run-pi raw-args) -> integer?
;;
;; 参数
;; ----
;; raw-args : list?
;; 原始命令行参数字符串列表（含 gf/pi 命令前缀）。
;;
;; 返回值
;; ------
;; integer?
;; 进程退出码：成功为 0，错误为 1。

(import (liii check)
  (liii string)
  (liii path)
  (liii os)
  (liii shutil)
  (liii subprocess)
  (liii either)
  (liii sys)
  (liii pi code core failure)
  (liii pi code cli args)
  (liii pi code core prompt)
  (liii pi code core extensions)
  (liii pi code core extensions loader)
  (gfcode app cli impl)
) ;import

(check-set-mode! 'report-failed)

;; 1. --help：输出帮助并返回 0
(let ((status #f))
  (let ((out
          (with-output-to-string
            (lambda () (set! status (run-pi '("gf" "pi" "--help"))))
          ) ;with-output-to-string
        ) ;out
       ) ;
    (check status => 0)
    (check-true (string-contains? out "Usage:"))
  ) ;let
) ;let

;; 2. 未知子命令前缀走主流程，空消息且无匹配 flow 时回退到帮助（非交互环境），
;;    返回 0
(let ((status #f))
  (with-output-to-string
    (lambda ()
      (with-input-from-string "" (lambda () (set! status (run-pi '("gf" "pi")))))
    ) ;lambda
  ) ;with-output-to-string
  (check status => 0)
) ;let

;; 3. 错误被 catch 兜住，返回退出码 1（构造需要 --model 的 --provider 错误）
(let ((status #f))
  (let ((err
          (let ((p (open-output-string)))
            (define (capture-thunk)
              (let ((orig *stderr*))
                (dynamic-wind (lambda () (set! *stderr* p))
                  (lambda () (set! status (run-pi '("gf" "pi" "--provider"
                                                    "google"))))
                  (lambda () (set! *stderr* orig))
                ) ;dynamic-wind
              ) ;let
            ) ;define
            (capture-thunk)
            (get-output-string p)
          ) ;let
        ) ;err
       ) ;
    (check status => 1)
  ) ;let
) ;let

;; 4. install 缺少文件参数时返回 1
(let ((status #f))
  (let ((p (open-output-string)))
    (let ((orig *stderr*))
      (dynamic-wind (lambda () (set! *stderr* p))
        (lambda () (set! status (run-pi '("gf" "pi" "install"))))
        (lambda () (set! *stderr* orig))
      ) ;dynamic-wind
    ) ;let
  ) ;let
  (check status => 1)
) ;let

;; 5. uninstall 缺少名称参数时返回 1
(let ((status #f))
  (let ((p (open-output-string)))
    (let ((orig *stderr*))
      (dynamic-wind (lambda () (set! *stderr* p))
        (lambda () (set! status (run-pi '("gf" "pi" "uninstall"))))
        (lambda () (set! *stderr* orig))
      ) ;dynamic-wind
    ) ;let
  ) ;let
  (check status => 1)
) ;let

;; 6. install -l 与 uninstall -l 完整流程
(let* ((temp-dir
         (path-join (path-temp-dir)
           (string-append "gf-cli-install-uninstall-" (number->string (getpid)))
         ) ;path-join
       ) ;temp-dir
       (orig-cwd (getcwd))
      ) ;
  (when (path-exists? temp-dir)
    (rmtree (path->string temp-dir) #t)
  ) ;when
  (path-mkdir temp-dir :parents #t :exist-ok #t)
  (path-write-text (path-join temp-dir "tps.scm")
    "(define-library (gfcode tps) (import (scheme base)) (export extension) (begin (define (extension api) \"tps\")))\n"
  ) ;path-write-text

  (chdir (path->string temp-dir))
  (dynamic-wind (lambda () #f)
    (lambda ()
      ;; 首次局部安装成功 (0)
      (let ((status #f))
        (let ((out
                (with-output-to-string
                  (lambda () (set! status (run-pi '("gf" "pi" "install" "-l"
                                                    "tps.scm"))))
                ) ;with-output-to-string
              ) ;out
             ) ;
          (check status => 0)
          (check-true (string-contains? out "Installed extension to "))
          (check-true (path-exists? (path-join temp-dir ".gf" "gfcode" "tps.scm")))
        ) ;let
      ) ;let

      ;; 未带 -f 重复安装失败 (1)
      (let ((status #f))
        (let ((p (open-output-string)))
          (let ((orig *stderr*))
            (dynamic-wind (lambda () (set! *stderr* p))
              (lambda () (set! status (run-pi '("gf" "pi" "install" "-l"
                                                "tps.scm"))))
              (lambda () (set! *stderr* orig))
            ) ;dynamic-wind
          ) ;let
        ) ;let
        (check status => 1)
      ) ;let

      ;; 携带 -f 覆盖安装成功 (0)
      (let ((status #f))
        (let ((out
                (with-output-to-string
                  (lambda () (set! status (run-pi '("gf" "pi" "install" "-l"
                                                    "-f" "tps.scm"))))
                ) ;with-output-to-string
              ) ;out
             ) ;
          (check status => 0)
          (check-true (string-contains? out "Installed extension to "))
        ) ;let
      ) ;let

      ;; 局部卸载成功 (0)
      (let ((status #f))
        (let ((out
                (with-output-to-string
                  (lambda () (set! status (run-pi '("gf" "pi" "uninstall" "-l"
                                                    "tps"))))
                ) ;with-output-to-string
              ) ;out
             ) ;
          (check status => 0)
          (check-true (string-contains? out "Uninstalled extension from "))
          (check-false (path-exists? (path-join temp-dir ".gf" "gfcode" "tps.scm")))
        ) ;let
      ) ;let

      ;; 再次局部卸载失败 (1)
      (let ((status #f))
        (let ((p (open-output-string)))
          (let ((orig *stderr*))
            (dynamic-wind (lambda () (set! *stderr* p))
              (lambda () (set! status (run-pi '("gf" "pi" "uninstall" "-l" "tps"))))
              (lambda () (set! *stderr* orig))
            ) ;dynamic-wind
          ) ;let
        ) ;let
        (check status => 1)
      ) ;let
    ) ;lambda
    (lambda ()
      (chdir orig-cwd)
      (when (path-exists? temp-dir)
        (rmtree (path->string temp-dir) #t)
      ) ;when
    ) ;lambda
  ) ;dynamic-wind
) ;let*

;; 7. install -l 与 uninstall -l 目录包完整流程
(let* ((temp-dir
         (path-join (path-temp-dir)
           (string-append "gf-cli-install-dir-" (number->string (getpid)))
         ) ;path-join
       ) ;temp-dir
       (pkg-dir (path-join temp-dir "src" "gfcode" "simplify"))
       (orig-cwd (getcwd))
      ) ;
  (when (path-exists? temp-dir)
    (rmtree (path->string temp-dir) #t)
  ) ;when
  (path-mkdir pkg-dir :parents #t :exist-ok #t)
  (path-write-text (path-join pkg-dir "index.scm")
    "(define-library (gfcode simplify index) (import (scheme base)) (export extension) (begin (define (extension api) 'simplify)))\n"
  ) ;path-write-text

  (chdir (path->string temp-dir))
  (dynamic-wind (lambda () #f)
    (lambda ()
      ;; 首次局部目录安装成功 (0)
      (let ((status #f))
        (let ((out
                (with-output-to-string
                  (lambda () (set! status (run-pi '("gf" "pi" "install" "-l"
                                                    "src"))))
                ) ;with-output-to-string
              ) ;out
             ) ;
          (check status => 0)
          (check-true (string-contains? out "Installed extension to "))
          (check-true (path-exists? (path-join temp-dir ".gf" "gfcode" "simplify" "index.scm"))
          ) ;check-true
        ) ;let
      ) ;let

      ;; 未带 -f 重复安装失败 (1)
      (let ((status #f))
        (let ((p (open-output-string)))
          (let ((orig *stderr*))
            (dynamic-wind (lambda () (set! *stderr* p))
              (lambda () (set! status (run-pi '("gf" "pi" "install" "-l" "src"))))
              (lambda () (set! *stderr* orig))
            ) ;dynamic-wind
          ) ;let
        ) ;let
        (check status => 1)
      ) ;let

      ;; 局部卸载目录成功 (0)
      (let ((status #f))
        (let ((out
                (with-output-to-string
                  (lambda () (set! status (run-pi '("gf" "pi" "uninstall" "-l"
                                                    "simplify"))))
                ) ;with-output-to-string
              ) ;out
             ) ;
          (check status => 0)
          (check-true (string-contains? out "Uninstalled extension from "))
          (check-false (path-exists? (path-join temp-dir ".gf" "gfcode" "simplify")))
        ) ;let
      ) ;let
    ) ;lambda
    (lambda ()
      (chdir orig-cwd)
      (when (path-exists? temp-dir)
        (rmtree (path->string temp-dir) #t)
      ) ;when
    ) ;lambda
  ) ;dynamic-wind
) ;let*

;; 8. install -l 远程仓库完整流程（本地裸仓库模拟远程 URL）
(let* ((temp-dir
         (path-join (path-temp-dir)
           (string-append "gf-cli-install-remote-" (number->string (getpid)))
         ) ;path-join
       ) ;temp-dir
       (work-dir (path-join temp-dir "work"))
       (work-dir-str (path->string work-dir))
       (bare-dir-str (path->string (path-join temp-dir "remote.git")))
       (remote-url (string-append "file://" bare-dir-str))
       (bad-url (string-append "file://" (path->string (path-join temp-dir "no-such.git")))
       ) ;bad-url
       (pkg-dir (path-join work-dir "gfcode" "simplify"))
       (orig-cwd (getcwd))
      ) ;
  (when (path-exists? temp-dir)
    (rmtree (path->string temp-dir) #t)
  ) ;when
  (path-mkdir pkg-dir :parents #t :exist-ok #t)
  (path-write-text (path-join pkg-dir "index.scm")
    "(define-library (gfcode simplify index) (import (scheme base)) (export extension) (begin (define (extension api) 'simplify)))\n"
  ) ;path-write-text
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

  (chdir work-dir-str)
  (dynamic-wind (lambda () #f)
    (lambda ()
      ;; 首次局部远程仓库安装成功 (0)
      (let ((status #f))
        (let ((out
                (with-output-to-string
                  (lambda () (set! status (run-pi (list "gf" "pi" "install" "-l" remote-url))))
                ) ;with-output-to-string
              ) ;out
             ) ;
          (check status => 0)
          (check-true (string-contains? out "Installed extension to "))
          (check-true (path-exists? (path-join work-dir ".gf" "gfcode" "simplify" "index.scm"))
          ) ;check-true
        ) ;let
      ) ;let

      ;; 未带 -f 重复安装失败 (1)
      (let ((status #f))
        (let ((p (open-output-string)))
          (let ((orig *stderr*))
            (dynamic-wind (lambda () (set! *stderr* p))
              (lambda () (set! status (run-pi (list "gf" "pi" "install" "-l" remote-url))))
              (lambda () (set! *stderr* orig))
            ) ;dynamic-wind
          ) ;let
        ) ;let
        (check status => 1)
      ) ;let

      ;; 局部卸载目录成功 (0)
      (let ((status #f))
        (let ((out
                (with-output-to-string
                  (lambda () (set! status (run-pi '("gf" "pi" "uninstall" "-l"
                                                    "simplify"))))
                ) ;with-output-to-string
              ) ;out
             ) ;
          (check status => 0)
          (check-true (string-contains? out "Uninstalled extension from "))
          (check-false (path-exists? (path-join work-dir ".gf" "gfcode" "simplify")))
        ) ;let
      ) ;let

      ;; 克隆失败退出码 1
      (let ((status #f))
        (let ((p (open-output-string)))
          (let ((orig *stderr*))
            (dynamic-wind (lambda () (set! *stderr* p))
              (lambda () (set! status (run-pi (list "gf" "pi" "install" "-l" bad-url))))
              (lambda () (set! *stderr* orig))
            ) ;dynamic-wind
          ) ;let
        ) ;let
        (check status => 1)
      ) ;let
    ) ;lambda
    (lambda ()
      (chdir orig-cwd)
      (when (path-exists? temp-dir)
        (rmtree (path->string temp-dir) #t)
      ) ;when
    ) ;lambda
  ) ;dynamic-wind
) ;let*

(check-report)

;; --plan 回归：--plan 仍是布尔标志，其后的位置参数由通用 CLI 初始消息机制处理，
;; 不由 --plan 消费。规划态由 session_start 先于首条消息生效，消息只发送一次。
(let* ((repo-root
         (let loop
           ((p (path-parent (path (library-file)))) (n 0))
           (cond ((> n 8) #f)
                 ((path-file? (path-join p "gfproject.json")) (path->string p))
                 (else (loop (path-parent p) (+ n 1)))
           ) ;cond
         ) ;let
       ) ;repo-root
       (ext-path (path->string (path-join repo-root "plan" "gfcode" "plan-mode" "index.scm"))
       ) ;ext-path
       (api (make-extension-api))
       (reg (extension-api-registry api))
       (res (pi-load-extension ext-path api))
      ) ;
  (check (eq? (cdr (assq 'status res)) 'ok) => #t)
  (with-extension-registry reg
    (lambda ()
      (let* ((parsed (parse-pi-args '("--plan" "分析登录流程")))
             (messages (pi-args-ref parsed 'messages))
            ) ;
        ;; --plan 为布尔标志，不接受取值参数
        (check (pi-args-ref parsed 'plan) => #t)
        ;; 正文作为位置参数落入 messages，随后组装为初始提示（通用 CLI 行为，不由 --plan 消费）
        (check messages => '("分析登录流程"))
        (let-values (((initial rest) (build-initial-prompt #f "" messages)))
          (check initial => "分析登录流程")
          (check rest => '())
        ) ;let-values
        ;; 仅 --plan 不带正文时 messages 为空，仍进入规划态等待输入
        (check (pi-args-ref (parse-pi-args '("--plan")) 'messages) => '())
      ) ;let*
    ) ;lambda
  ) ;with-extension-registry
) ;let*

(check-report)
