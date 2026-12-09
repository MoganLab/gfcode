;; sh-guard-load-policy
;; 加载并合并内置、用户和项目三层 Guard JSON 配置。
;;
;; 语法
;; ----
;; (sh-guard-load-policy cwd [builtin-path user-path project-path])
;;
;; 参数
;; ----
;; cwd : string?
;; 项目工作目录。
;;
;; opt-paths : string?
;; 可选的三个显式配置路径，用于隔离测试。
;;
;; 返回值
;; ----
;; sh-guard-policy?
;; 同 ID 规则由后层覆盖；配置损坏时返回带 config-error 的策略，不能被 allow 覆盖。

(set! *load-path*
  (append (list "." ".." "../.." "../../.." "../../../.." "../../../../..")
    *load-path*
  ) ;append
) ;set!

(import (scheme base)
  (liii check)
  (liii path)
  (liii shutil)
  (gfcode guard config)
  (gfcode guard policy)
  (gfcode guard types)
) ;import
(check-set-mode! 'report-failed)

(define root (path-join (path-temp-dir) "gf-guard-policy-test"))

(define builtin (path-join root "builtin.json"))

(define user (path-join root "user.json"))

(define project (path-join root "project.json"))
(when (path-exists? root)
  (rmtree (path->string root) #t)
) ;when
(path-mkdir root :parents #t :exist-ok #t)

(path-write-text builtin
  "{\"rules\":[{\"id\":\"echo\",\"effect\":\"block\",\"command\":\"echo\"},{\"id\":\"git\",\"effect\":\"block\",\"command\":\"git\"}]}"
) ;path-write-text
(path-write-text user
  "{\"rules\":[{\"id\":\"echo\",\"effect\":\"allow\",\"priority\":10,\"command\":\"echo\"}]}"
) ;path-write-text
(path-write-text project
  "{\"rules\":[{\"id\":\"echo\",\"effect\":\"block\",\"priority\":20,\"command\":\"echo\"}]}"
) ;path-write-text

(let ((policy (sh-guard-load-policy "."
                (path->string builtin)
                (path->string user)
                (path->string project)
              ) ;sh-guard-load-policy
      ) ;policy
     ) ;
  (check-false (sh-guard-policy-config-error policy))
  (check (length (sh-guard-policy-rules policy)) => 2)
  (check (sh-guard-decision-effect (sh-guard-decide-invocations '() policy))
    =>
    'allow
  ) ;check
  (check
    (sh-guard-decision-effect
      (sh-guard-decide-invocations '(((command . "echo")
                                      (args)
                                      (dynamic-command? . #f)
                                      (dynamic-args? . #f)))
        policy
      ) ;sh-guard-decide-invocations
    ) ;sh-guard-decision-effect
    =>
    'block
  ) ;check
) ;let

(path-write-text user "{broken")
(let ((policy (sh-guard-load-policy "."
                (path->string builtin)
                (path->string user)
                (path->string project)
              ) ;sh-guard-load-policy
      ) ;policy
     ) ;
  (check-true (string? (sh-guard-policy-config-error policy)))
  (check (sh-guard-decision-effect (sh-guard-decide-invocations '() policy))
    =>
    'block
  ) ;check
) ;let

(rmtree (path->string root) #t)

(check-report)
