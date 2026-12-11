;; display-pi-help
;; 输出 Pi 命令行工具的使用帮助信息。
;;
;; 语法
;; ----
;; (display-pi-help)
;;
;; 参数
;; ----
;; 无
;;
;; 返回值
;; ----
;; unspecified
;; 将帮助文本输出到当前输出端口。

(import (liii raw-string)
  (liii json)
  (liii path)
  (liii sys)
  (srfi srfi-13)
  (gfcode app cli help)
  (liii check)
  (liii string)
) ;import

(check-set-mode! 'report-failed)

;; 期望版本：被加载代码根 gfproject.json 的 package.version，直接读文件，
;; 不复用被测代码的解析函数。

(define %test-source-file (library-file))

(define (%code-root)
  (let loop
    ((p (path-parent (path %test-source-file))) (n 0))
    (cond ((> n 8) #f)
          ((path-file? (path-join p "gfproject.json")) (path->string p))
          (else (loop (path-parent p) (+ n 1)))
    ) ;cond
  ) ;let
) ;define

(define %expected-version
  (json-ref-string
    (json-ref
      (string->json (path-read-text (path-join (%code-root) "gfproject.json")))
      "package"
    ) ;json-ref
    "version"
    #f
  ) ;json-ref-string
) ;define

(let ((out (with-output-to-string (lambda () (display-pi-help)))))
  (check-true (string-contains? out "Usage:"))
  (check-true (string-contains? out "--help"))
  (check-true (string-contains? out "--list-models"))
  (check-false (string-contains? out "--auto-review"))

  ;; 首行版本号来自被加载的 gfcode 代码根，而不是 Goldfish 的 (version)
  (let ((first-line (car (string-split out "\n"))))
    (check-true (string-prefix? "gf pi v" first-line))
    (check-true (string-contains? first-line %expected-version))
    (unless (string=? %expected-version (version))
      (check-false (string-contains? first-line (version)))
    ) ;unless
  ) ;let
) ;let

(check-report)
