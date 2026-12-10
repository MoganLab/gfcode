;; physical-path
;; 写目标的物理落点判定：相对 cwd 解析后，逐级向上检查整条链路是否无符号链接。
;; 全程无链接则返回解析后的绝对路径；存在（含悬空）符号链接则返回 #f，表示
;; 真实落点不可判定，调用方需 fail-closed。
;;
;; 语法
;; ----
;; (physical-path raw cwd) -> path | #f
;;
;; 参数
;; ----
;; raw : string?
;; 写目标的原始路径，可能是相对或绝对路径。
;;
;; cwd : string?
;; 主工作目录，相对 raw 以其为前缀解析。
;;
;; 返回值
;; ----
;; path | #f
;; 全程无符号链接时返回物理解析后的绝对路径；链路含符号链接时返回 #f。

(import (scheme base)
  (liii check)
  (liii os)
  (liii path)
  (liii shutil)
  (gfcode guard path-match)
) ;import
(check-set-mode! 'report-failed)

;; 真实存在的目录：物理解析为绝对路径。
(let* ((root (path->string (path-join (path-temp-dir) "gf-physical-probe")))
       (sub (path->string (path-join root "sub")))
      ) ;
  (when (path-exists? (path root))
    (rmtree root #t)
  ) ;when
  (path-mkdir sub :parents #t :exist-ok #t)

  ;; 绝对路径：返回 resolve 后的 path。
  (check-true (path? (physical-path sub root)))
  (check (path->string (physical-path sub root))
    =>
    (path->string (path-resolve (path sub)))
  ) ;check

  ;; 相对路径：以 cwd 为前缀解析。
  (check (path->string (physical-path "sub" root))
    =>
    (path->string (path-resolve (path-join (path root) (path "sub"))))
  ) ;check

  (rmtree root #t)
) ;let*

;; 悬空符号链接：link-free? 判定为 #f，physical-path 返回 #f。
(when (not (os-windows?))
  (let* ((root (path->string (path-join (path-temp-dir) "gf-physical-dangling")))
         (link (path->string (path-join root "dangling")))
        ) ;
    (when (path-exists? (path root))
      (rmtree root #t)
    ) ;when
    (path-mkdir root :parents #t :exist-ok #t)
    ;; 指向不存在目标的符号链接。
    (system (string-append "ln -s " (path->string (path-join root "nope")) " " link)
    ) ;system

    (check (physical-path link root) => #f)

    (rmtree root #t)
  ) ;let*
) ;when

(check-report)
