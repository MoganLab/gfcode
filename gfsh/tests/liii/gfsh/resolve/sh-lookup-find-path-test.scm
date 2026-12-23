;; sh-lookup-find-path
;; 查询 find 的解析路径，供 type/which 使用。
;;
;; 语法
;; ----
;; (sh-lookup-find-path [env-get [path-dirs-fn]])
;;
;; 参数
;; ----
;; env-get : procedure?（可选，默认 getenv）
;; 环境变量读取函数，便于注入伪造 scoop/WINDIR。
;; path-dirs-fn : procedure?（可选，默认读 PATH 拆分）
;; 返回 PATH 目录列表的函数，便于注入。
;;
;; 返回值
;; -----
;; string? 或 #f
;; 命中返回 GNU find 绝对路径，落空返回 #f（不抛异常、不写注册表）。

(import (scheme base)
  (liii check)
  (liii os)
  (liii path)
  (liii string)
  (liii tempfile)
  (liii gfsh resolve)
) ;import

(check-set-mode! 'report-failed)

(when (os-windows?)
  (with-temp-dir
    (lambda (root)
      ;; 用临时目录伪造 scoop 结构：shims/find.exe 命中即返回
      (let* ((base (path-join root "shims-home"))
             (shims (path-join base "shims"))
             (find-exe (path-join shims "find.exe"))
             (base-str (path->string base))
            ) ;
        (path-mkdir shims :parents #t :exist-ok #t)
        (path-write-text (path->string find-exe) "fake")
        (let ((env-get (lambda (k) (if (string=? k "SCOOP") base-str #f))))
          (check (sh-lookup-find-path env-get (lambda () '())) => (path->string find-exe))
        ) ;let
      ) ;let*

      ;; shims 缺失时回退到 apps/uutils-findutils/current/find.exe
      (let* ((base (path-join root "apps-home"))
             (apps (path-join base "apps" "uutils-findutils" "current"))
             (find-exe (path-join apps "find.exe"))
             (base-str (path->string base))
            ) ;
        (path-mkdir apps :parents #t :exist-ok #t)
        (path-write-text (path->string find-exe) "fake")
        (let ((env-get (lambda (k) (if (string=? k "SCOOP") base-str #f))))
          (check (sh-lookup-find-path env-get (lambda () '())) => (path->string find-exe))
        ) ;let
      ) ;let*

      ;; 候选都不存在且 PATH 为空 → 返回 #f（查询式，不抛异常）
      (let ((env-get (lambda (k) (if (string=? k "SCOOP") "Z:\\no_such" #f))))
        (check (sh-lookup-find-path env-get (lambda () '())) => #f)
      ) ;let

      ;; PATH 命中但位于 System32 → 排除（不返回原生 find）
      (let* ((fake-win (path-join root "fakewin"))
             (sys32 (path-join fake-win "System32"))
             (native-find (path-join sys32 "find.exe"))
             (fake-win-str (path->string fake-win))
            ) ;
        (path-mkdir sys32 :parents #t :exist-ok #t)
        (path-write-text (path->string native-find) "native")
        (let* ((env-get
                 (lambda (k)
                   (cond ((string=? k "SCOOP") "Z:\\no_such")
                         ((string=? k "WINDIR") fake-win-str)
                         (else #f)
                   ) ;cond
                 ) ;lambda
               ) ;env-get
               (resolved
                 (sh-lookup-find-path env-get (lambda () (list (path->string native-find))))
               ) ;resolved
              ) ;
          (check resolved => #f)
        ) ;let*
      ) ;let*

      ;; PATH 命中且非 System32 → 返回该路径
      (let* ((fake-bin (path-join root "fakebin"))
             (gnu-find (path-join fake-bin "find.exe"))
            ) ;
        (path-mkdir fake-bin :parents #t :exist-ok #t)
        (path-write-text (path->string gnu-find) "gnu")
        (let* ((env-get
                 (lambda (k)
                   (cond ((string=? k "SCOOP") "Z:\\no_such")
                         ((string=? k "WINDIR") "C:\\Windows")
                         (else #f)
                   ) ;cond
                 ) ;lambda
               ) ;env-get
               (resolved
                 (sh-lookup-find-path env-get (lambda () (list (path->string fake-bin))))
               ) ;resolved
              ) ;
          (check resolved => (path->string gnu-find))
        ) ;let*
      ) ;let*
    ) ;lambda
  ) ;with-temp-dir
) ;when

;; 非 Windows：恒返回 #f
(when (not (os-windows?))
  (check (sh-lookup-find-path) => #f)
) ;when

(check-report)
