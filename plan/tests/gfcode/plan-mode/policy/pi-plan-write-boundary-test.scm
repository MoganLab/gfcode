;; pi-plan-write-boundary
;; 验证 planning 态叠加层与默认 guard policy 组合后，edit / write 仅在系统
;; 临时目录放行，工作区与普通外部目录被拦截，退出 planning 态后恢复。
;;
;; 语法
;; ----
;; (check-write-boundary cwd)
;;
;; 参数
;; ----
;; cwd : string? 临时工作区目录，用于解析 pathPrefix 与写目标。
;;
;; 返回值
;; ----
;; 无返回值；逐条 check 决策 effect。
;; 临时目录内 allow；工作区内、工作区外普通目录 block；pop 后叠加层恢复为空。

(import (scheme base)
  (liii check)
  (liii os)
  (liii path)
  (liii shutil)
  (liii string)
  (gfcode guard config)
  (gfcode guard overlay)
  (gfcode guard policy)
  (gfcode guard types)
  (gfcode plan-mode policy)
) ;import
(check-set-mode! 'report-failed)

(define (file-invocation tool raw-path)
  (list (cons 'tool tool)
    (cons 'command tool)
    (cons 'args (list raw-path))
    (cons 'dynamic-command? #f)
    (cons 'dynamic-args? #f)
    (cons 'write-target raw-path)
  ) ;list
) ;define

(define (effect tool raw-path policy cwd)
  (sh-guard-decision-effect (sh-guard-decide-invocations (list (file-invocation tool raw-path)) policy cwd)
  ) ;sh-guard-decision-effect
) ;define

(let* ((tmp-parent
         (path->string (path-parent (path (path-temp-dir))))
       ) ;tmp-parent
       (workspace (path->string (path-join tmp-parent "gf-plan-boundary-ws")))
       (outside (path->string (path-join tmp-parent "gf-plan-boundary-out")))
       (tmpfile (path->string (path-join (path-temp-dir) "gf-plan-boundary-tmp.txt")))
       (base (sh-guard-load-policy workspace))
      ) ;
  (when (path-exists? (path workspace))
    (rmtree workspace #t)
  ) ;when
  (when (path-exists? (path outside))
    (rmtree outside #t)
  ) ;when
  (path-mkdir workspace :parents #t :exist-ok #t)
  (path-mkdir outside :parents #t :exist-ok #t)

  ;; 进入 planning 态：叠加层把写入限制在临时目录。
  (pi-plan-push-guard-policy!)
  (let ((policy (sh-guard-overlay-policy base)))
    (check-false (sh-guard-policy-config-error policy))
    ;; 系统临时目录内放行 edit / write
    (check (effect "write" tmpfile policy workspace) => 'allow)
    (check (effect "edit" tmpfile policy workspace) => 'allow)
    ;; 工作区内拦截（block.edit.inside-workspace / block.write.inside-workspace）
    (check (effect "write"
             (path->string (path-join workspace "notes.txt"))
             policy
             workspace
           ) ;effect
      =>
      'block
    ) ;check
    (check (effect "edit"
             (path->string (path-join workspace "sub" "a.txt"))
             policy
             workspace
           ) ;effect
      =>
      'block
    ) ;check
    ;; 工作区外普通目录拦截（默认 block.*.outside-workspace）
    (check (effect "write" (path->string (path-join outside "x.txt")) policy workspace)
      =>
      'block
    ) ;check
    (check (effect "edit" (path->string (path-join outside "y.txt")) policy workspace)
      =>
      'block
    ) ;check
  ) ;let

  ;; 离开 planning 态：叠加层恢复为空，工作区内写入重新可用。
  (pi-plan-pop-guard-policy!)
  (check (sh-guard-overlay-rule-ids) => '())
  (let ((policy (sh-guard-overlay-policy base)))
    (check (effect "write"
             (path->string (path-join workspace "notes.txt"))
             policy
             workspace
           ) ;effect
      =>
      'allow
    ) ;check
  ) ;let

  (rmtree workspace #t)
  (rmtree outside #t)
) ;let*

(check-report)
