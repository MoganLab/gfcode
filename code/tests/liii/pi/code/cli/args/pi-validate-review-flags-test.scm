;; pi-validate-review-flags
;; 校验 review 相关命令行参数的组合合法性。
;;
;; 语法
;; ----
;; (pi-validate-review-flags parsed)
;;
;; 参数
;; ----
;; parsed : alist
;; 解析后的参数字典。
;;
;; 返回值
;; ----
;; 不返回
;; 参数组合非法时抛出错误。

(set! *load-path*
  (append (list "../review" "../web-search" "review" "web-search") *load-path*)
) ;set!

(import (liii check)
  (liii pi code cli args)
  (liii pi code cli args query)
  (liii pi code core extensions)
) ;import

(check-set-mode! 'report-failed)

;; 扩展加载后回填 unknown-flags，使 review flag 参与解析与校验

(define (parse-and-apply argv)
  (let ((reg (default-extension-registry)))
    (pi-apply-unknown-flags! (parse-pi-args argv) reg)
  ) ;let
) ;define

;; code-review 组合
(check (pi-validate-review-flags (parse-and-apply '("--code-review"))) => #t)
(check (pi-validate-review-flags (parse-and-apply '())) => #t)
(check (pi-validate-review-flags (parse-and-apply '("--code-review" "--staged")))
  =>
  #t
) ;check
(check (pi-validate-review-flags (parse-and-apply '("--code-review"
                                                    "--ref=main")))
  =>
  #t
) ;check

;; 依赖缺失报可读错误；自动审查默认启用，--auto-review 已移除（进入 unknown-flags）
(check-catch 'pi-arg-error
  (pi-validate-review-flags (parse-and-apply '("--staged")))
) ;check-catch
(check-catch 'pi-arg-error
  (pi-validate-review-flags (parse-and-apply '("--ref=main")))
) ;check-catch

;; simplify 互斥与组合
(check
  (pi-validate-review-flags (pi-args-set (parse-and-apply '("--ref=main")) 'simplify #t)
  ) ;pi-validate-review-flags
  =>
  #t
) ;check
(check
  (pi-validate-review-flags (pi-args-set (parse-and-apply '("--staged")) 'simplify #t)
  ) ;pi-validate-review-flags
  =>
  #t
) ;check
(check-catch 'pi-arg-error
  (pi-validate-review-flags (pi-args-set (parse-and-apply '("--code-review")) 'simplify #t)
  ) ;pi-validate-review-flags
) ;check-catch

(check-report)
