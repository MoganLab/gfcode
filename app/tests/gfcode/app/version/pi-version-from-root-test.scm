;; pi-version-from-root
;; 读取指定代码根目录下 gfproject.json 的 package.version。
;;
;; 语法
;; ----
;; (pi-version-from-root root)
;;
;; 参数
;; ----
;; root : string?
;; 代码根目录路径，其中直接包含 gfproject.json。
;;
;; 返回值
;; ----
;; string? 或 #f
;; package.version 字符串；root 非字符串、缺 gfproject.json、坏 JSON、缺 package
;; 段或版本非字符串时返回 #f，不抛异常。

(import (scheme base)
  (liii check)
  (liii path)
  (liii tempfile)
  (gfcode app version)
) ;import

(check-set-mode! 'report-failed)

(with-temp-dir
  (lambda (base)
    (define (make-root name . parts)
      (let ((dir (apply path-join (cons base (cons name parts)))))
        (path-mkdir dir :parents #t :exist-ok #t)
        (path->string dir)
      ) ;let
    ) ;define
    (define (write-project root text)
      (path-write-text (path-join root "gfproject.json") text)
      root
    ) ;define

    ;; 1. 源码仓库根：完整 package 段
    (check (pi-version-from-root (write-project (make-root "repo")
                                   "{\"package\": {\"name\": \"pi\", \"organization\": \"liii\", \"version\": \"2026.12.5\"}}"
                                 ) ;write-project
           ) ;pi-version-from-root
      =>
      "2026.12.5"
    ) ;check

    ;; 2. 安装布局根：site-lisp/<org>/<name>/<version> 下直接含 gfproject.json
    (check (pi-version-from-root (write-project (make-root "site-lisp" "liii" "pi" "v2026.12.3")
                                   "{\"package\": {\"name\": \"pi\", \"organization\": \"liii\", \"version\": \"2026.12.3\"}}"
                                 ) ;write-project
           ) ;pi-version-from-root
      =>
      "2026.12.3"
    ) ;check

    ;; 3. 缺 gfproject.json
    (check (pi-version-from-root (make-root "no-project")) => #f)

    ;; 4. gfproject.json 不是合法 JSON
    (check (pi-version-from-root (write-project (make-root "bad-json") "{not json"))
      =>
      #f
    ) ;check

    ;; 5. 缺 package 段（用户层配置只有 tools 与 depends）
    (check (pi-version-from-root (write-project (make-root "no-package")
                                   "{\"tools\": {\"pi\": {\"package\": \"pi@liii\"}}, \"depends\": {}}"
                                 ) ;write-project
           ) ;pi-version-from-root
      =>
      #f
    ) ;check

    ;; 6. package.version 不是字符串
    (check (pi-version-from-root (write-project (make-root "bad-version")
                                   "{\"package\": {\"name\": \"pi\", \"version\": 20261205}}"
                                 ) ;write-project
           ) ;pi-version-from-root
      =>
      #f
    ) ;check

    ;; 7. package 段不是对象
    (check (pi-version-from-root (write-project (make-root "bad-package") "{\"package\": \"pi\"}")
           ) ;pi-version-from-root
      =>
      #f
    ) ;check

    ;; 8. root 非字符串或目录不存在
    (check (pi-version-from-root #f) => #f)
    (check (pi-version-from-root 123) => #f)
    (check (pi-version-from-root (path->string (path-join base "absent"))) => #f)
  ) ;lambda
) ;with-temp-dir

(check-report)
