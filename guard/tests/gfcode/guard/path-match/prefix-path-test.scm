;; prefix-path
;; 规则侧前缀路径解析：先展开 @tmpdir 记号，@workspace 等价于 "."（主 cwd），
;; 再尝试物理解析（无符号链接时用物理路径），无法物理解析时退回词法 resolve 路径。
;; 前缀是可信锚点，物理优先避免经链接绕过工作区边界。
;;
;; 语法
;; ----
;; (prefix-path raw cwd) -> path
;;
;; 参数
;; ----
;; raw : string?
;; 规则侧前缀原始路径，可能含 @tmpdir / @workspace 记号。
;;
;; cwd : string?
;; 主工作目录，@workspace 记号及相对路径以其为基准。
;;
;; 返回值
;; ----
;; path
;; 解析后的绝对路径。@workspace 记号替换为 "."；物理可解析用物理路径，
;; 否则退回词法 resolve 路径（始终返回 path，不返回 #f）。

(import (scheme base)
  (liii check)
  (liii path)
  (liii shutil)
  (gfcode guard path-match)
) ;import
(check-set-mode! 'report-failed)

(let* ((root (path->string (path-join (path-temp-dir) "gf-prefix-probe")))
       (sub (path->string (path-join root "sub")))
      ) ;
  (when (path-exists? (path root))
    (rmtree root #t)
  ) ;when
  (path-mkdir sub :parents #t :exist-ok #t)

  ;; @workspace 记号等价于 "."：解析为 cwd。
  (check (path->string (prefix-path "@workspace" root))
    =>
    (path->string (path-resolve (path-join (path root) (path "."))))
  ) ;check
  (check (path->string (prefix-path "@workspace" root))
    =>
    (path->string (prefix-path "." root))
  ) ;check

  ;; "." 同样解析为 cwd。
  (check (path->string (prefix-path "." root))
    =>
    (path->string (path-resolve (path-join (path root) (path "."))))
  ) ;check

  ;; 真实目录：物理可解析，返回 resolve 后的绝对路径。
  (check (path->string (prefix-path sub root))
    =>
    (path->string (path-resolve (path sub)))
  ) ;check

  ;; 相对路径：以 cwd 为前缀解析。
  (check (path->string (prefix-path "sub" root))
    =>
    (path->string (path-resolve (path-join (path root) (path "sub"))))
  ) ;check

  ;; 不存在的绝对路径：物理不可解析时退回词法 resolve，仍返回 path。
  (check-true (path? (prefix-path "/no/such/dir" root)))

  (rmtree root #t)
) ;let*

(check-report)
