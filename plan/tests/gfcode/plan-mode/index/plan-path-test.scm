;; plan-path
;; CLI --path 标志注册与校验：必须显式配合 --plan，路径必须以 .md 结尾。
;;
;; 语法
;; ----
;; (extension api . ignored)
;;
;; 参数
;; ----
;; api : extension-api?
;; 扩展宿主 API 实例。
;;
;; 返回值
;; ----
;; string
;; 加载标记 "plan-mode-loaded"。
;; --path 必须配合 --plan 使用，单独使用、或配合 --no-autoplan 均抛
;; pi-arg-error；--path 取值必须是非空且以 .md 结尾的字符串（不带值时解析
;; 为 #t），否则抛 pi-arg-error。--plan --path plan.md 与
;; --plan --auto --path plan.md 校验通过。

(set! *load-path* (append '("../code" "../agent" "../ai") *load-path*))
(import (scheme base)
  (liii check)
  (liii string)
  (liii error)
  (liii pi code core extensions)
  (liii pi code core extensions loader)
  (liii pi code cli args query)
) ;import
(check-set-mode! 'report-failed)

;; 注册检查：--path 注册为带参标志，键为 plan-path。
(let* ((api (make-extension-api))
       (reg (extension-api-registry api))
       (res (pi-load-extension "gfcode/plan-mode/index.scm" api))
       (flag (find-extension-flag api "--path"))
      ) ;
  (check (eq? (cdr (assq 'status res)) 'ok) => #t)
  (check-true (extension-flag-def? flag))
  (check (extension-flag-def-flag flag) => "--path")
  (check (extension-flag-def-key flag) => 'plan-path)
  (check-true (extension-flag-def-takes-arg? flag))
) ;let*

;; validator：--path 必须配合 --plan，且路径以 .md 结尾。
(let* ((api (make-extension-api))
       (reg (extension-api-registry api))
       (res (pi-load-extension "gfcode/plan-mode/index.scm" api))
       (validators (extension-registry-validators reg))
       (run-validator
         (lambda (parsed) (for-each (lambda (v) (v parsed)) validators) #t)
       ) ;run-validator
      ) ;
  (check (eq? (cdr (assq 'status res)) 'ok) => #t)
  ;; --plan --path plan.md：通过
  (check (run-validator (list (cons 'plan #t) (cons 'plan-path "plan.md"))) => #t)
  ;; --plan --auto --path plan.md：通过
  (check (run-validator (list (cons 'plan #t) (cons 'auto #t) (cons 'plan-path "plan.md"))
         ) ;run-validator
    =>
    #t
  ) ;check
  ;; --plan --path docs/deep/plan.md：嵌套路径通过
  (check (run-validator (list (cons 'plan #t) (cons 'plan-path "docs/deep/plan.md")))
    =>
    #t
  ) ;check
  ;; 仅 --path plan.md（无 --plan）：抛 pi-arg-error
  (check-catch 'pi-arg-error (run-validator (list (cons 'plan-path "plan.md"))))
  ;; --plan --no-autoplan --path plan.md：--plan 与 --no-autoplan 互斥报错
  (check-catch 'pi-arg-error
    (run-validator (list (cons 'plan #t) (cons 'no-autoplan #t) (cons 'plan-path "plan.md"))
    ) ;run-validator
  ) ;check-catch
  ;; --plan --path plan.txt：非 .md 后缀报错
  (check-catch 'pi-arg-error
    (run-validator (list (cons 'plan #t) (cons 'plan-path "plan.txt")))
  ) ;check-catch
  ;; --plan --path plan.md.bak：后缀非 .md 报错
  (check-catch 'pi-arg-error
    (run-validator (list (cons 'plan #t) (cons 'plan-path "plan.md.bak")))
  ) ;check-catch
  ;; --plan --path PLAN.MD：区分大小写，.MD 不等于 .md 报错
  (check-catch 'pi-arg-error
    (run-validator (list (cons 'plan #t) (cons 'plan-path "PLAN.MD")))
  ) ;check-catch
  ;; --plan --path ""：空字符串不以 .md 结尾报错
  (check-catch 'pi-arg-error
    (run-validator (list (cons 'plan #t) (cons 'plan-path "")))
  ) ;check-catch
  ;; --plan --path（缺省值解析为 #t）：非字符串真值报错
  (check-catch 'pi-arg-error
    (run-validator (list (cons 'plan #t) (cons 'plan-path #t)))
  ) ;check-catch
) ;let*

;; 配置增强器：--path 值透传到会话构造（由 lifecycle 测试覆盖写入行为）。
(let* ((api (make-extension-api))
       (reg (extension-api-registry api))
       (res (pi-load-extension "gfcode/plan-mode/index.scm" api))
       (augmenters (extension-registry-augmenters-list reg))
       (probe
         (lambda (parsed cfg) (for-each (lambda (aug) (aug cfg parsed)) augmenters) #t)
       ) ;probe
      ) ;
  (check (eq? (cdr (assq 'status res)) 'ok) => #t)
  ;; --plan --path plan.md：增强器不抛错
  (check (probe (list (cons 'plan #t) (cons 'plan-path "plan.md")) '((tui? . #t)))
    =>
    #t
  ) ;check
) ;let*

(check-report)
