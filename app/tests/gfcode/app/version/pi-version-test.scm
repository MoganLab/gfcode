;; pi-version
;; gfcode 自身版本号：取实际加载代码根的 package.version，失败按既定顺序兜底。
;;
;; 语法
;; ----
;; (pi-version)
;;
;; 参数
;; ----
;; 无
;;
;; 返回值
;; ----
;; string?
;; 被加载代码根 gfproject.json 的 package.version；解析失败时依次回退工具注册
;; 目录与 Goldfish 的 (version)，任何情况下都返回字符串且不抛异常。

(import (scheme base)
  (liii check)
  (liii json)
  (liii path)
  (liii string)
  (liii sys)
  (gfcode app version)
) ;import

(check-set-mode! 'report-failed)

;; 本测试从源码仓库加载 version.scm，期望值取自仓库根 gfproject.json，
;; 不复用被测函数，避免自证。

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

;; 1. 期望值本身可解析（测试前置条件）
(check-true (string? %expected-version))

;; 2. 版本号取自实际加载的代码根，而不是 Goldfish 的 (version)
(check (pi-version) => %expected-version)

;; 3. gfcode 版本与 Goldfish 版本不同时，不得回退到 (version)
(unless (string=? %expected-version (version))
  (check-false (string=? (pi-version) (version)))
) ;unless

(check-report)
