;; sh-guard-extra-workspace-prefixes
;; 用 resolve-fn 把当前 extra workspace 目录列表解析为前缀列表，过滤非字符串项。
;; resolve-fn 由 policy 传入，物理解析在 filter 谓词之外完成。
;;
;; 语法
;; ----
;; (sh-guard-extra-workspace-prefixes resolve-fn) -> list
;;
;; 参数
;; ----
;; resolve-fn : procedure?
;; 单参数过程，接受目录字符串，返回解析后的前缀（path 或字符串）。
;;
;; 返回值
;; ----
;; list
;; 当前绑定的 extra workspace 经 resolve-fn 解析后的前缀列表，非字符串项被跳过；
;; 未绑定时为空列表。列表顺序与绑定顺序一致。

(import (scheme base) (liii check) (gfcode guard workspace))
(check-set-mode! 'report-failed)

;; 未绑定：空列表。
(check (sh-guard-extra-workspace-prefixes (lambda (d) d)) => '())

;; 字符串项经 resolve-fn 映射，保持顺序。
(check
  (sh-guard-with-extra-workspaces '("/a" "/b")
    (lambda ()
      (sh-guard-extra-workspace-prefixes (lambda (d) (string-append d "!\\")))
    ) ;lambda
  ) ;sh-guard-with-extra-workspaces
  =>
  '("/a!\\" "/b!\\")
) ;check

;; 非字符串项被跳过。
(check
  (sh-guard-with-extra-workspaces '("/a" 123 "/b")
    (lambda () (sh-guard-extra-workspace-prefixes (lambda (d) d)))
  ) ;sh-guard-with-extra-workspaces
  =>
  '("/a" "/b")
) ;check

;; 作用域结束后恢复为空。
(check (sh-guard-extra-workspace-prefixes (lambda (d) d)) => '())

(check-report)
