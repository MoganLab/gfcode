;; sh-guard-check-bash-redirect
;; 默认策略下 Bash 重定向写操作的工作区写保护与临时目录放行。
;;
;; 语法
;; ----
;; (sh-guard-check-bash command cwd policy)
;;
;; 参数
;; ----
;; command : string?
;; bash 命令文本。
;;
;; cwd : string?
;; 工作区目录，用于解析写目标与 pathPrefix。
;;
;; policy : sh-guard-policy?
;; 当前策略快照。
;;
;; 返回值
;; ----
;; sh-guard-decision?
;; 工作区内的重定向写放行；工作区外的写拦截；系统临时目录内的写由
;; allow.bash.tmpdir 放行；写目标无法静态确定时 fail-closed 拦截。

(import (scheme base)
  (liii check)
  (liii os)
  (liii path)
  (liii shutil)
  (liii json)
  (liii gfsh parser)
  (gfcode guard config)
  (gfcode guard tool-adapter)
  (gfcode guard workspace)
  (gfcode guard types)
) ;import
(check-set-mode! 'report-failed)

(define (effect decision)
  (sh-guard-decision-effect decision)
) ;define

(define (ids decision)
  (map sh-guard-violation-rule-id (sh-guard-decision-violations decision))
) ;define

(define (check-bash command cwd policy)
  (sh-guard-check-bash command cwd policy)
) ;define

;; Windows 反斜杠在 bash 中是转义符，重定向路径用正斜杠形式拼接。

(define (bash-path p)
  (if (os-windows?)
    (let loop
      ((cs (string->list p)) (acc ""))
      (if (null? cs)
        acc
        (loop (cdr cs)
          (string-append acc (if (char=? (car cs) #\\) "/" (string (car cs))))
        ) ;loop
      ) ;if
    ) ;let
    p
  ) ;if
) ;define

;; 内置默认策略：edit/write/bash 工作区外写保护 + 三类工具的临时目录放行。

(define default-policy
  (sh-guard-parse-policy
    (string->json (path-read-text (path (sh-guard-default-policy-path))))
  ) ;sh-guard-parse-policy
) ;define

;; 工作区根：用 getcwd 解析为绝对路径，相对写目标据此判定。

(define ws (getcwd))

;; 工作区内的重定向写放行。
(check (effect (check-bash "echo hi > a.txt" ws default-policy)) => 'allow)
(check (effect (check-bash "git log >> sub/notes.txt" ws default-policy))
  =>
  'allow
) ;check
(check (effect (check-bash "make 2> err.txt" ws default-policy)) => 'allow)

;; 工作区外的重定向写被拦截。
(check (effect (check-bash "echo hi > ../outside.txt" ws default-policy))
  =>
  'block
) ;check
(check (ids (check-bash "echo hi > ../outside.txt" ws default-policy))
  =>
  '("block.bash.outside-workspace")
) ;check
(check (effect (check-bash "make 2> ../error.log" ws default-policy)) => 'block)
(check (effect (check-bash "echo hi > /etc/test.txt" ws default-policy))
  =>
  'block
) ;check

;; 无写操作不受路径规则约束（普通命令仍 allow）。
(check (effect (check-bash "echo hi" ws default-policy)) => 'allow)
(check (effect (check-bash "rm -rf tmp" ws default-policy)) => 'allow)

;; /dev/null 不产生写目标，放行。
(check (effect (check-bash "cmd > /dev/null" ws default-policy)) => 'allow)
(check (effect (check-bash "make 2>&1" ws default-policy)) => 'allow)
(check (effect (check-bash "wc -l < in.txt" ws default-policy)) => 'allow)

;; 多重重定向：只要任一写目标越界即整体 block。
(check (effect (check-bash "cmd > inside.txt 2> ../outside.txt" ws default-policy))
  =>
  'block
) ;check
(check (effect (check-bash "cmd > a.txt 2> b.txt" ws default-policy)) => 'allow)

;; 动态写目标无法确定时 fail-closed 拦截。
(check (effect (check-bash "echo hi > $OUT" ws default-policy)) => 'block)
(check (effect (check-bash "echo hi > $(mktemp)" ws default-policy)) => 'block)

;; 变量赋值可静态展开时按实际路径判定。
(check (effect (check-bash "OUT=a.txt; echo hi > \"$OUT\"" ws default-policy))
  =>
  'allow
) ;check
(check (effect (check-bash "OUT=../a.txt; echo hi > \"$OUT\"" ws default-policy))
  =>
  'block
) ;check

;; cd 到工作区外后重定向：写目标落在工作区外，被拦截。
(check (effect (check-bash "cd .. && echo hi > a.txt" ws default-policy))
  =>
  'block
) ;check
;; cd 到子目录后重定向：仍在工作区内，放行。
(check (effect (check-bash "cd sub && echo hi > a.txt" ws default-policy))
  =>
  'allow
) ;check
;; cd 到动态目录后重定向：cwd 不可定，写目标无法确定，fail-closed。
(check (effect (check-bash "cd $D && echo hi > a.txt" ws default-policy))
  =>
  'block
) ;check

;; ---- 系统临时目录放行（allow.bash.tmpdir 优先级 30 高于写保护 20）----

(define saved-tmpdir (getenv "TMPDIR"))

(define tmpdir-probe-root
  (path->string (path-join (path (path-temp-dir)) "gf-guard-bash-redirect-probe"))
) ;define
(check-true (putenv "TMPDIR" tmpdir-probe-root))

;; 落在系统临时目录内的重定向写放行。
(let ((tmp-file (path->string (path-join (path tmpdir-probe-root) "out.txt"))))
  (check
    (effect (check-bash (string-append "echo hi > " (bash-path tmp-file)) ws default-policy)
    ) ;effect
    =>
    'allow
  ) ;check
) ;let

;; 临时目录内的越界写不会被 outside-workspace 拦截（allow 优先）。
(check
  (effect
    (check-bash
      (string-append "echo hi > "
        (bash-path (path->string (path-join (path tmpdir-probe-root) "sub" "x.txt")))
      ) ;string-append
      ws
      default-policy
    ) ;check-bash
  ) ;effect
  =>
  'allow
) ;check

(check-true (putenv "TMPDIR" (if (string? saved-tmpdir) saved-tmpdir "")))

;; ---- 额外工作区：bash 重定向写目标在 extra workspace 内也放行 ----
;; 用只含 bash 工作区外拦截的策略，隔离 @tmpdir 放行的影响。

(define (bash-path p)
  ;; Windows 反斜杠在 bash 中是转义符，重定向路径用正斜杠形式拼接。
  (if (os-windows?)
    (let loop
      ((cs (string->list p)) (acc ""))
      (if (null? cs)
        acc
        (loop (cdr cs)
          (string-append acc (if (char=? (car cs) #\\) "/" (string (car cs))))
        ) ;loop
      ) ;if
    ) ;let
    p
  ) ;if
) ;define

;; 用只含 bash 工作区外拦截的策略，隔离 @tmpdir 放行的影响。

(define bash-only-policy
  (sh-guard-parse-policy (string->json "{\"rules\":[{\"id\":\"block.bash.outside-workspace\",\"effect\":\"block\",\"priority\":20,\"tool\":\"bash\",\"pathPrefix\":\".\",\"pathPrefixNegate\":true,\"reason\":\"outside\"}]}"
                         ) ;string->json
  ) ;sh-guard-parse-policy
) ;define

(let* ((root (path->string (path-join (path-temp-dir) "gf-guard-bash-extra-ws")))
       (workspace (path->string (path-join root "workspace")))
       (extra (path->string (path-join root "extra")))
       (outside (path->string (path-join root "outside")))
       (extra-file (path->string (path-join extra "redirect.txt")))
       (outside-file (path->string (path-join outside "redirect.txt")))
      ) ;
  (when (path-exists? (path root))
    (rmtree root #t)
  ) ;when
  (path-mkdir workspace :parents #t :exist-ok #t)
  (path-mkdir extra :parents #t :exist-ok #t)
  (path-mkdir outside :parents #t :exist-ok #t)
  ;; 未绑定 extra：重定向到 extra 目录被拦截。
  (check
    (effect (check-bash (string-append "echo hi > " (bash-path extra-file))
              workspace
              bash-only-policy
            ) ;check-bash
    ) ;effect
    =>
    'block
  ) ;check
  ;; 绑定 extra：重定向到 extra 目录放行。
  (check
    (effect
      (sh-guard-with-extra-workspaces (list extra)
        (lambda ()
          (check-bash (string-append "echo hi > " (bash-path extra-file))
            workspace
            bash-only-policy
          ) ;check-bash
        ) ;lambda
      ) ;sh-guard-with-extra-workspaces
    ) ;effect
    =>
    'allow
  ) ;check
  ;; 不在任何工作区内仍拦截。
  (check
    (effect
      (sh-guard-with-extra-workspaces (list extra)
        (lambda ()
          (check-bash (string-append "echo hi > " (bash-path outside-file))
            workspace
            bash-only-policy
          ) ;check-bash
        ) ;lambda
      ) ;sh-guard-with-extra-workspaces
    ) ;effect
    =>
    'block
  ) ;check
  (rmtree root #t)
) ;let*

;; 终止性 env 选项不产生 invocation，但重定向写仍发生：
;; 工作区外写目标应被拦截，工作区内放行。
(check (effect (check-bash "env --version > ../outside.txt" ws default-policy))
  =>
  'block
) ;check
(check (ids (check-bash "env --version > ../outside.txt" ws default-policy))
  =>
  '("block.bash.outside-workspace")
) ;check
(check (effect (check-bash "env --help > inside.txt" ws default-policy))
  =>
  'allow
) ;check
;; 动态重定向目标：fail-closed 拦截。
(check (effect (check-bash "env --version > $OUT" ws default-policy)) => 'block)

(check-report)
