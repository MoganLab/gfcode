;; PI_HELP_TEXT
;; Pi CLI 命令行工具的使用帮助文本常量。
;;
;; 语法
;; ----
;; PI_HELP_TEXT
;;
;; 参数
;; ----
;; 无
;;
;; 返回值
;; ----
;; string
;; 完整的帮助文本字符串；首行为 gf pi v<gfcode 版本>[ (开发者仓库根)]。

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

(define %first-line (car (string-split PI_HELP_TEXT "\n")))

(check-true (string? PI_HELP_TEXT))
(check-true (string-contains? PI_HELP_TEXT "gf pi - AI coding assistant script mode")
) ;check-true
(check-true (string-contains? PI_HELP_TEXT "--model"))
(check-true (string-contains? PI_HELP_TEXT "--thinking"))
(check-true (string-contains? PI_HELP_TEXT "--bash"))
(check-true (string-contains? PI_HELP_TEXT "--no-prompt-history"))
(check-true (string-contains? PI_HELP_TEXT "Arrow Up history"))
(check-false (string-contains? PI_HELP_TEXT "--auto-review"))
(check-false (string-contains? PI_HELP_TEXT "--code-review"))
(check-false (string-contains? PI_HELP_TEXT "--staged"))

;; 首行版本号来自被加载的 gfcode 代码根，而不是 Goldfish 的 (version)
(check-true (string-prefix? "gf pi v" %first-line))
(check-true (string-contains? %first-line %expected-version))
(unless (string=? %expected-version (version))
  (check-false (string-contains? %first-line (version)))
) ;unless

(check-report)
