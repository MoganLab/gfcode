;; parse-pi-args
;; 解析 Pi 命令行中的 review 参数。
;;
;; 语法
;; ----
;; (parse-pi-args argv)
;;
;; 参数
;; ----
;; argv : list
;; 不包含可执行文件名称的字符串参数列表。
;;
;; 返回值
;; ----
;; alist
;; 解析后的参数字典。

(set! *load-path*
  (append (list "../review" "../web-search" "review" "web-search") *load-path*)
) ;set!

(import (liii check) (liii pi code cli args) (liii pi code core extensions))

(check-set-mode! 'report-failed)

;; 扩展加载（review/web-search 经 discovery 仲裁）后回填 unknown-flags，
;; 使 review 扩展注册的 flag 参与解析。

(define (parse-and-apply argv)
  (let ((reg (default-extension-registry)))
    (pi-apply-unknown-flags! (parse-pi-args argv) reg)
  ) ;let
) ;define

;; pi-parse-args：code-review 相关开关
(let ((p (parse-and-apply '("--code-review"))))
  (check (pi-args-ref p 'code-review) => #t)
  (check (pi-args-ref p 'staged) => #f)
  (check (pi-args-ref p 'review-ref) => #f)
) ;let

(let ((p (parse-and-apply '("--code-review" "--staged" "--ref=main" "src/a.ts"
                            "src/b.py")
         ) ;parse-and-apply
      ) ;p
     ) ;
  (check (pi-args-ref p 'code-review) => #t)
  (check (pi-args-ref p 'staged) => #t)
  (check (pi-args-ref p 'review-ref) => "main")
  (check (pi-args-ref p 'messages) => '("src/a.ts" "src/b.py"))
) ;let

;; 分离形式 --ref main
(let ((p (parse-and-apply '("--code-review" "--ref" "v1"))))
  (check (pi-args-ref p 'review-ref) => "v1")
  (check (pi-args-ref p 'messages) => '())
) ;let

;; 自动审查默认启用；--auto-review 已移除，作为未知选项处理
(let ((p (parse-pi-args '("--auto-review"))))
  (check (pi-args-ref p 'unknown-flags) => '(("--auto-review" . #t)))
) ;let

;; 未知选项仍进入 unknown-flags
(let ((p (parse-pi-args '("--refactor"))))
  (check (pi-args-ref p 'unknown-flags) => '(("--refactor" . #t)))
) ;let

(check-report)
