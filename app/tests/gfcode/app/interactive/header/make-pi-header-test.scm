;; make-pi-header
;; 构造并返回新的 make-pi-header 实例组件。
;;
;; 语法
;; ----
;; (make-pi-header ...)
;;
;; 参数
;; ----
;; 详见语法说明。
;;
;; 返回值
;; ----
;; component?
;; 返回构造的实例。

(import (scheme base)
  (liii check)
  (liii json)
  (liii os)
  (liii path)
  (liii string)
  (liii sys)
  (liii tui text-width)
  (liii tui component)
  (gfcode app interactive header)
) ;import

(check-set-mode! 'report)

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

(let* ((hdr (make-pi-header))
       (lines (component-render hdr 80))
       (plain-lines (map strip-ansi lines))
      ) ;
  (check (component? hdr) => #t)
  (check (length lines) => 6)
  (check-false (string=? (list-ref plain-lines 0) ""))
  (check-true (string-contains? (list-ref plain-lines 0) "▄"))
  (check-true (string-contains? (list-ref plain-lines 1) " gfcode v"))
  ;; 版本号来自被加载的 gfcode 代码根，而不是 Goldfish 的 (version)。
  (check-true (string-contains? (list-ref plain-lines 1) %expected-version))
  (unless (string=? %expected-version (version))
    (check-false (string-contains? (list-ref plain-lines 1) (version)))
  ) ;unless
  ;; 本测试从源码仓库加载 header.scm，属开发者模式，版本号后应有仓库根标记 ( ... )。
  ;; 不断言具体仓库名（CI 上 checkout 目录名与本地可能不同）。
  (check-true (string-contains? (list-ref plain-lines 1) " ("))
  (check-true (string-contains? (list-ref plain-lines 1) ")"))
  (check-true (string-contains? (list-ref plain-lines 2)
                (if (os-windows?) "alt+q follow up" "alt+enter follow up")
              ) ;string-contains?
  ) ;check-true
  (check-true (string-contains? (list-ref plain-lines 2) "esc escape"))
  (check-true (string-contains? (list-ref plain-lines 2) "@ paths"))
  (check-true (string-contains? (list-ref plain-lines 2) "/ commands"))
  (check-true (string-contains? (list-ref plain-lines 2) "! bash"))
  (check-false (string-contains? (list-ref plain-lines 2) "ctrl+o"))
  (check-false (string=? (list-ref plain-lines 3) ""))
  (check-true (string-contains? (list-ref plain-lines 3) "▄"))
  (check-true (string-contains? (list-ref plain-lines 4)
                "gfcode can explain its own features"
              ) ;string-contains?
  ) ;check-true
  (check (list-ref plain-lines 5) => "")
) ;let*

(let* ((hdr (make-pi-header :version "1.2.3"))
       (lines (component-render hdr 80))
       (plain-lines (map strip-ansi lines))
      ) ;
  (check-true (string-contains? (list-ref plain-lines 1) " gfcode v1.2.3"))
) ;let*

;; Logo 品牌色来自公共 (gfcode app brand) 常量：Header 渲染仍包含三种颜色
(let* ((hdr (make-pi-header)) (raw (string-join (component-render hdr 80) "\n")))
  (check-true (string-contains? raw "38;2;54;180;229"))
  (check-true (string-contains? raw "38;2;147;213;11"))
  (check-true (string-contains? raw "38;2;250;66;56"))
) ;let*

(check-report)
