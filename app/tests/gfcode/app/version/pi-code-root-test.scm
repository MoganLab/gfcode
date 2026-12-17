;; pi-code-root
;; 实际加载代码的代码根：从本库源码文件向上查找最近的、含 gfproject.json 的目录。
;;
;; 语法
;; ----
;; (pi-code-root)
;;
;; 参数
;; ----
;; 无
;;
;; 返回值
;; ----
;; string? 或 #f
;; 含 gfproject.json 的目录路径；源码仓库下为仓库根，正式安装布局下为
;; ~/.gf/site-lisp/<organization>/<name>/<version>。无源码文件信息或向上查找
;; 超过最大层数仍未命中时返回 #f，不抛异常。

(import (scheme base)
  (liii check)
  (liii path)
  (liii string)
  (liii sys)
  (gfcode app version)
) ;import

(check-set-mode! 'report-failed)

;; 本测试从源码仓库加载 version.scm，期望代码根为仓库根，不复用被测函数。

(define %test-source-file (library-file))

;; 期望值：从测试文件向上找最近的 gfproject.json 所在目录。

(define %expected-root
  (let loop
    ((p (path-parent (path %test-source-file))) (n 0))
    (cond ((> n 8) #f)
          ((path-file? (path-join p "gfproject.json")) (path->string p))
          (else (loop (path-parent p) (+ n 1)))
    ) ;cond
  ) ;let
) ;define

;; 1. 前置条件：期望根确实含 gfproject.json
(check-true (string? %expected-root))
(check-true (path-file? (path-join (path %expected-root) "gfproject.json")))

;; 2. pi-code-root 返回值与期望根指向同一目录（兼容路径分隔符差异）
(check-true (string? (pi-code-root)))
(check (path->string (path (pi-code-root)))
  =>
  (path->string (path %expected-root))
) ;check

;; 3. 返回的根下能解析出与 pi-version 一致的版本号，确保 code-root 与
;;    version 解析同源。
(check (pi-version-from-root (pi-code-root)) => (pi-version))

(check-report)
