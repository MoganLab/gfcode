;; pi-help-version-cwd
;; 集成测试：子进程在临时空目录、用户 HOME、仓库根三类 cwd 下加载被测代码并
;; 输出 gf pi 帮助文本，断言首行版本恒为被测代码的 package.version，
;; 证明版本号与当前工作目录、工具注册层无关。
;;
;; 语法
;; ----
;; (pi-help-version-cwd ...)
;;
;; 参数
;; ----
;; 无（全部以子进程方式运行，不读写真实 ~/.gf/agent）
;;
;; 返回值
;; ----
;; unspecified
;; 断言全部通过时无输出；失败时由 check 报告。

(import (liii check)
  (liii json)
  (liii string)
  (liii path)
  (liii os)
  (liii sys)
  (liii shutil)
  (liii subprocess)
  (liii either)
  (srfi srfi-13)
) ;import

(check-set-mode! 'report-failed)

;; 被测代码根：自本测试文件向上找最近的含 gfproject.json 的目录。

(define %repo-root
  (let loop
    ((p (path-parent (path (library-file)))) (n 0))
    (cond ((> n 8) #f)
          ((path-file? (path-join p "gfproject.json")) (path->string p))
          (else (loop (path-parent p) (+ n 1)))
    ) ;cond
  ) ;let
) ;define

;; 期望版本：直接读被测代码根的 gfproject.json，不复用被测解析函数。

(define %expected-version
  (json-ref-string
    (json-ref (string->json (path-read-text (path-join %repo-root "gfproject.json")))
      "package"
    ) ;json-ref
    "version"
    #f
  ) ;json-ref-string
) ;define

(define (%load-path-args)
  (apply append
    (map
      (lambda (d) (list "-I" (path->string (path-join %repo-root d))))
      '("app" "code" "ai" "agent" "highlight")
    ) ;map
  ) ;apply
) ;define

(let* ((base
         (path-join (path-temp-dir)
           (string-append "gf-pi-help-version-" (number->string (getpid)))
         ) ;path-join
       ) ;base
       (probe (path-join base "probe.scm"))
       (empty-cwd (path-join base "empty"))
      ) ;
  (when (path-exists? base)
    (rmtree (path->string base) #t)
  ) ;when
  (path-mkdir empty-cwd :parents #t :exist-ok #t)
  (path-write-text probe
    "(import (gfcode app cli help))\n(display PI_HELP_TEXT)\n"
  ) ;path-write-text
  (define (first-line-in cwd)
    (let ((res
            (run-either (append (list (executable)) (%load-path-args) (list (path->string probe)))
              :cwd     (path->string cwd)
              :timeout 120
              :stdout  'capture
              :stderr  'capture
            ) ;run-either
          ) ;res
         ) ;
      (car
        (string-split (if (either-right? res) (to-right res) (process-error-stdout (to-left res)))
          "\n"
        ) ;string-split
      ) ;car
    ) ;let
  ) ;define
  (dynamic-wind (lambda () #f)
    (lambda ()
      (let ((lines (map first-line-in (list empty-cwd (path-home) %repo-root))))
        (for-each
          (lambda (line)
            (check-true (string-prefix? "gf pi v" line))
            (check-true (string-contains? line %expected-version))
            ;; 被测代码从源码仓库加载，属开发者模式，带仓库根标记。
            (check-true (string-contains? line " ("))
            (unless (string=? %expected-version (version))
              (check-false (string-contains? line (version)))
            ) ;unless
          ) ;lambda
          lines
        ) ;for-each
        ;; 三类工作目录输出同一行版本
        (check (length lines) => 3)
        (check (list-ref lines 0) => (list-ref lines 1))
        (check (list-ref lines 0) => (list-ref lines 2))
      ) ;let
    ) ;lambda
    (lambda () (when (path-exists? base) (rmtree (path->string base) #t)))
  ) ;dynamic-wind
) ;let*

(check-report)
