;; sh-guard-check-bash-touch
;; 默认策略下 touch 命令自身写目标的工作区写保护、临时目录放行与符号链接
;; 跟随/不跟随边界。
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
;; 工作区内的命令写目标放行；工作区外的写拦截；系统临时目录内的写由
;; allow.bash.tmpdir 放行；写目标无法静态确定时 fail-closed 拦截。
;; 默认形式跟随最终符号链接（指向工作区外则拦截），-h 只改链接本身
;; （工作区内链接指向外部也放行）。

(import (scheme base)
  (liii check)
  (liii os)
  (liii path)
  (liii shutil)
  (liii json)
  (liii tempfile)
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

;; Windows 反斜杠在 bash 中是转义符，路径用正斜杠形式拼接。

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

;; 单引号 shell 引用：路径用单引号包襄，内嵌单引号以 '"'"' 转义。

(define (sh-quote p)
  (define (quote-char c)
    (if (char=? c #\') "'\"'\"'" (string c))
  ) ;define
  (string-append "'"
    (let loop
      ((cs (string->list p)) (acc ""))
      (if (null? cs) acc (loop (cdr cs) (string-append acc (quote-char (car cs)))))
    ) ;let
    "'"
  ) ;string-append
) ;define

;; 内置默认策略：edit/write/bash 工作区外写保护 + 临时目录放行。

(define default-policy
  (sh-guard-parse-policy
    (string->json (path-read-text (path (sh-guard-default-policy-path))))
  ) ;sh-guard-parse-policy
) ;define

(define ws (getcwd))

;; ---- touch ----

;; 工作区内 touch：放行。
(check (effect (check-bash "touch a.txt" ws default-policy)) => 'allow)

;; touch 多文件其一越界：整体 block。
(check (effect (check-bash "touch a.txt ../outside.txt" ws default-policy))
  =>
  'block
) ;check
(check (ids (check-bash "touch a.txt ../outside.txt" ws default-policy))
  =>
  '("block.bash.outside-workspace")
) ;check

;; 工作区外 touch：拦截。
(check (effect (check-bash "touch ../outside.txt" ws default-policy)) => 'block)

;; -d/-r 取值被跳过，不影响写目标裁决。
(check (effect (check-bash "touch -d yesterday a.txt" ws default-policy))
  =>
  'allow
) ;check
(check (effect (check-bash "touch -r ref a.txt" ws default-policy)) => 'allow)

;; -h 工作区内符号链接：放行（仅改链接本身，不跟随 referent）。
(check (effect (check-bash "touch -h a" ws default-policy)) => 'allow)

;; 动态操作数：fail-closed。
(check (effect (check-bash "touch $FILE" ws default-policy)) => 'block)

;; 无操作数：fail-closed。
(check (effect (check-bash "touch" ws default-policy)) => 'block)

;; --help 不产生写目标：放行。
(check (effect (check-bash "touch --help" ws default-policy)) => 'allow)

;; 临时目录内 touch：放行。使用 make-temp-dir 创建独占目录，避免删除
;; 预存在的固定目录；dynamic-wind 保证异常/断言失败也恢复 TMPDIR 与清理。
(let ((saved-tmpdir (getenv "TMPDIR"))
      (tmpdir-root (make-temp-dir "gf-guard-touch-"))
     ) ;
  (dynamic-wind (lambda () (check-true (putenv "TMPDIR" tmpdir-root)))
    (lambda ()
      (let ((tmp-file (path->string (path-join (path tmpdir-root) "stamp.txt"))))
        (check
          (effect (check-bash (string-append "touch " (bash-path tmp-file)) ws default-policy)
          ) ;effect
          =>
          'allow
        ) ;check
      ) ;let
    ) ;lambda
    (lambda ()
      (if (string? saved-tmpdir)
        (check-true (putenv "TMPDIR" saved-tmpdir))
        (check-true (unsetenv "TMPDIR"))
      ) ;if
      (when (path-exists? (path tmpdir-root))
        (rmtree tmpdir-root #t)
      ) ;when
    ) ;lambda
  ) ;dynamic-wind
) ;let

;; 符号链接边界：默认跟随最终符号链接，指向工作区外则拦截；
;; -h 只改链接本身，工作区内链接指向外部也放行。
;;
;; fixture 必须落在 @tmpdir 之外：allow.bash.tmpdir（优先级 30）压过
;; block.bash.outside-workspace（优先级 20），若 link 物理落点在 /tmp 下，
;; 默认策略会把"指向工作区外的写"误判为 allow。故把 fixture 根目录放到
;; 工作区父目录（非临时目录）下，路径经 sh-quote 引用并校验 ln 退出码，
;; dynamic-wind 保证异常也清理。
(unless (os-windows?)
  (let* ((root
           (path->string
             (path-join (path (path-parent (path ws))) "gf-guard-touch-symlink")
           ) ;path->string
         ) ;root
         (workspace (path->string (path-join (path root) "ws")))
         (outside (path->string (path-join (path root) "outside")))
         (link (path->string (path-join (path workspace) "link")))
        ) ;
    (when (path-exists? (path root))
      (rmtree root #t)
    ) ;when
    (dynamic-wind
      (lambda ()
        (path-mkdir workspace :parents #t :exist-ok #t)
        (path-mkdir outside :parents #t :exist-ok #t)
        (check-true
          (zero? (os-call (string-append "ln -s " (sh-quote outside) " " (sh-quote link)))
          ) ;zero?
        ) ;check-true
      ) ;lambda
      (lambda ()
        ;; -h 只改链接本身：按目录项裁决，不跟随 referent，放行。
        (check (effect (check-bash "touch -h link" workspace default-policy)) => 'allow)
        ;; 默认 touch 跟随最终符号链接，指向工作区外则拦截。
        (check (effect (check-bash "touch link" workspace default-policy)) => 'block)
        (check (ids (check-bash "touch link" workspace default-policy))
          =>
          '("block.bash.outside-workspace")
        ) ;check
      ) ;lambda
      (lambda () (when (path-exists? (path root)) (rmtree root #t)))
    ) ;dynamic-wind
  ) ;let*
) ;unless

(check-report)
