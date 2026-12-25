;; sh-guard-check-bash-command
;; 默认策略下 sed / cp / mv / rm 命令自身写目标的工作区写保护与临时目录放行。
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

;; 内置默认策略：edit/write/bash 工作区外写保护 + 临时目录放行。

(define default-policy
  (sh-guard-parse-policy
    (string->json (path-read-text (path (sh-guard-default-policy-path))))
  ) ;sh-guard-parse-policy
) ;define

(define ws (getcwd))

;; ---- sed 就地修改 ----

;; 工作区内就地修改：放行。
(check (effect (check-bash "sed -i s/a/b/ a.txt" ws default-policy)) => 'allow)

;; 工作区外就地修改：拦截。
(check (effect (check-bash "sed -i s/a/b/ ../outside.txt" ws default-policy))
  =>
  'block
) ;check
(check (ids (check-bash "sed -i s/a/b/ ../outside.txt" ws default-policy))
  =>
  '("block.bash.outside-workspace")
) ;check

;; 就地修改多文件，其一越界：整体 block。
(check (effect (check-bash "sed -i s/a/b/ a.txt ../outside.txt" ws default-policy))
  =>
  'block
) ;check

;; 带备份后缀越界：备份文件也越界，block。
(check (effect (check-bash "sed -i.bak s/a/b/ ../outside.txt" ws default-policy))
  =>
  'block
) ;check

;; 普通读取不受约束。
(check (effect (check-bash "sed -n 1p ../outside.txt" ws default-policy))
  =>
  'allow
) ;check
(check (effect (check-bash "sed s/a/b/ ../outside.txt" ws default-policy))
  =>
  'allow
) ;check

;; 动态输入文件：fail-closed。
(check (effect (check-bash "sed -i s/a/b/ $FILE" ws default-policy)) => 'block)

;; ---- cp 复制 ----

;; 工作区内复制：放行。
(check (effect (check-bash "cp a.txt b.txt" ws default-policy)) => 'allow)

;; 从工作区外读取、写入工作区内：放行（源不限制）。
(check (effect (check-bash "cp ../a.txt b.txt" ws default-policy)) => 'allow)

;; 写入工作区外：拦截。
(check (effect (check-bash "cp a.txt ../outside.txt" ws default-policy))
  =>
  'block
) ;check
(check (ids (check-bash "cp a.txt ../outside.txt" ws default-policy))
  =>
  '("block.bash.outside-workspace")
) ;check

;; -r 目录复制到工作区外：拦截。
(check (effect (check-bash "cp -r src ../dest" ws default-policy)) => 'block)

;; -t 指定工作区外目录：拦截。
(check (effect (check-bash "cp -t ../dest a b" ws default-policy)) => 'block)

;; --target-directory= 长形式越界：拦截。
(check (effect (check-bash "cp --target-directory=../dest a" ws default-policy))
  =>
  'block
) ;check

;; 动态目的地：fail-closed。
(check (effect (check-bash "cp a $DEST" ws default-policy)) => 'block)

;; ---- mv 移动 ----

;; 工作区内重命名：放行。
(check (effect (check-bash "mv a.txt b.txt" ws default-policy)) => 'allow)

;; 从工作区外移入工作区：源越界，拦截。
(check (effect (check-bash "mv ../a.txt b.txt" ws default-policy)) => 'block)
(check (ids (check-bash "mv ../a.txt b.txt" ws default-policy))
  =>
  '("block.bash.outside-workspace")
) ;check

;; 移动到工作区外：目的地越界，拦截。
(check (effect (check-bash "mv a.txt ../b.txt" ws default-policy)) => 'block)
(check (ids (check-bash "mv a.txt ../b.txt" ws default-policy))
  =>
  '("block.bash.outside-workspace")
) ;check

;; 两端都越界：拦截。
(check (effect (check-bash "mv ../a.txt ../b.txt" ws default-policy)) => 'block)

;; 多源移动，其一越界：整体 block。
(check (effect (check-bash "mv a.txt ../b.txt c.txt" ws default-policy))
  =>
  'block
) ;check

;; 多源全部在工作区内：放行。
(check (effect (check-bash "mv a.txt b.txt c.txt" ws default-policy)) => 'allow)

;; -t 指定工作区外目录：拦截。
(check (effect (check-bash "mv -t ../dest a b" ws default-policy)) => 'block)

;; --target-directory= 长形式越界：拦截。
(check (effect (check-bash "mv --target-directory=../dest a" ws default-policy))
  =>
  'block
) ;check

;; -T 工作区内移动：放行。
(check (effect (check-bash "mv -T a.txt b.txt" ws default-policy)) => 'allow)

;; 动态源：fail-closed。
(check (effect (check-bash "mv $SRC b.txt" ws default-policy)) => 'block)

;; 动态目的地：fail-closed。
(check (effect (check-bash "mv a.txt $DEST" ws default-policy)) => 'block)

;; ---- rm 删除目标 ----

;; 工作区内删除：放行。
(check (effect (check-bash "rm -rf tmp" ws default-policy)) => 'allow)

;; 删除工作区外文件：拦截。
(check (effect (check-bash "rm -rf ../outside" ws default-policy)) => 'block)
(check (ids (check-bash "rm -rf ../outside" ws default-policy))
  =>
  '("block.bash.outside-workspace")
) ;check

;; 多个删除目标其一越界：整体 block。
(check (effect (check-bash "rm a ../outside b" ws default-policy)) => 'block)

;; 全部在工作区内：放行。
(check (effect (check-bash "rm a b c" ws default-policy)) => 'allow)

;; 动态删除目标：fail-closed。
(check (effect (check-bash "rm $FILE" ws default-policy)) => 'block)

;; rm 无操作数：unknown-write-target，fail-closed。
(check (effect (check-bash "rm" ws default-policy)) => 'block)

;; rm 带重定向写目标：删除目标在工作区内仍被越界重定向拦截。
(check (effect (check-bash "rm a 2> ../err.txt" ws default-policy)) => 'block)

;; ---- 命令写目标与重定向写目标混合 ----

;; 命令写目标工作区内、重定向目标工作区外：block。
(check (effect (check-bash "sed -i s/a/b/ a.txt 2> ../err.txt" ws default-policy))
  =>
  'block
) ;check

;; 两者均在工作区内：放行。
(check (effect (check-bash "sed -i s/a/b/ a.txt 2> err.txt" ws default-policy))
  =>
  'allow
) ;check

;; ---- find 搜索与删除 ----

;; 只读 find 不受约束，即使从工作区外读取。
(check (effect (check-bash "find . -name '*.scm'" ws default-policy)) => 'allow)
(check (effect (check-bash "find ../outside -type f" ws default-policy))
  =>
  'allow
) ;check

;; 工作区内删除与输出放行；工作区外拦截。
(check (effect (check-bash "find . -maxdepth 2 -delete" ws default-policy))
  =>
  'allow
) ;check
(check (effect (check-bash "find .. -name tmp -prune -o -delete" ws default-policy))
  =>
  'block
) ;check
(check (ids (check-bash "find .. -delete" ws default-policy))
  =>
  '("block.bash.outside-workspace")
) ;check

(check (effect (check-bash "find . -fprint list.txt" ws default-policy))
  =>
  'allow
) ;check
(check (effect (check-bash "find . -fprint ../list.txt" ws default-policy))
  =>
  'block
) ;check
(check (effect (check-bash "find . -fprintf ../list.txt '%p\n'" ws default-policy))
  =>
  'block
) ;check
(check (effect (check-bash "find . -fprint /dev/stdout" ws default-policy))
  =>
  'allow
) ;check

;; 动态起点或 -L 链接模式下的删除 fail-closed。
(check (effect (check-bash "find $ROOT -delete" ws default-policy)) => 'block)
(check (effect (check-bash "find -L . -delete" ws default-policy)) => 'block)

;; -exec 内嵌 rm/cp/mv 受同一套写保护。
(check (effect (check-bash "find . -name '*.tmp' -exec rm {} +" ws default-policy))
  =>
  'allow
) ;check
(check (effect (check-bash "find ../outside -name '*.tmp' -exec rm {} +" ws default-policy)
       ) ;effect
  =>
  'block
) ;check
(check (effect (check-bash "find . -exec cp {} ../outside/copy \\;" ws default-policy))
  =>
  'block
) ;check
(check (effect (check-bash "find $ROOT -exec rm {} +" ws default-policy))
  =>
  'block
) ;check

;; -execdir 相对 {} 以外未知 cwd 下的相对写目标 fail-closed。
(check (effect (check-bash "find . -execdir rm sub/a \\;" ws default-policy))
  =>
  'block
) ;check

;; 内嵌 shell -c 不支持，按 analysis.error 拦截。
(check (effect (check-bash "find . -exec sh -c 'rm x' \\;" ws default-policy))
  =>
  'block
) ;check
(check (ids (check-bash "find . -exec sh -c 'rm x' \\;" ws default-policy))
  =>
  '("analysis.error")
) ;check


;; ---- 系统临时目录放行 ----

(define saved-tmpdir (getenv "TMPDIR"))

(define tmpdir-probe-root
  (path->string (path-join (path (path-temp-dir)) "gf-guard-bash-command-probe"))
) ;define
;; 临时目录内 find 删除与输出：放行。
(let ((tmp-dir (bash-path tmpdir-probe-root)))
  (check (effect (check-bash (string-append "find " tmp-dir " -delete") ws default-policy)
         ) ;effect
    =>
    'allow
  ) ;check
  (check (effect (check-bash (string-append "find " tmp-dir " -fprint " tmp-dir "/list.txt")
                   ws
                   default-policy
                 ) ;check-bash
         ) ;effect
    =>
    'allow
  ) ;check
) ;let

(check-true (putenv "TMPDIR" tmpdir-probe-root))

;; 临时目录内 sed 就地修改：放行。
(let ((tmp-file (path->string (path-join (path tmpdir-probe-root) "out.txt"))))
  (check
    (effect (check-bash (string-append "sed -i s/a/b/ " (bash-path tmp-file))
              ws
              default-policy
            ) ;check-bash
    ) ;effect
    =>
    'allow
  ) ;check
) ;let

;; 临时目录内 cp 写入：放行。
(let ((tmp-file (path->string (path-join (path tmpdir-probe-root) "dest.txt"))))
  (check
    (effect (check-bash (string-append "cp a " (bash-path tmp-file)) ws default-policy)
    ) ;effect
    =>
    'allow
  ) ;check
) ;let

;; 临时目录内 mv 目的地：放行（源 a.txt 在工作区内，目的地在临时目录）。
(let ((tmp-file (path->string (path-join (path tmpdir-probe-root) "moved.txt"))))
  (check
    (effect (check-bash (string-append "mv a " (bash-path tmp-file)) ws default-policy)
    ) ;effect
    =>
    'allow
  ) ;check
) ;let

;; 临时目录内删除：放行。
(let ((tmp-file (path->string (path-join (path tmpdir-probe-root) "trash.txt"))))
  (check
    (effect (check-bash (string-append "rm " (bash-path tmp-file)) ws default-policy)
    ) ;effect
    =>
    'allow
  ) ;check
) ;let

;; 临时目录内 find 删除与输出：放行。
(let ((tmp-dir (bash-path tmpdir-probe-root)))
  (check (effect (check-bash (string-append "find " tmp-dir " -delete") ws default-policy)
         ) ;effect
    =>
    'allow
  ) ;check
  (check (effect (check-bash (string-append "find " tmp-dir " -fprint " tmp-dir "/list.txt")
                   ws
                   default-policy
                 ) ;check-bash
         ) ;effect
    =>
    'allow
  ) ;check
) ;let

(check-true (putenv "TMPDIR" (if (string? saved-tmpdir) saved-tmpdir "")))

;; 符号链接重命名：mv 源是目录项变更，不应跟随 referent。
;; 工作区内符号链接指向工作区外，重命名该链接本身应放行。
(unless (os-windows?)
  (let* ((root
           (path->string (path-join (path (path-temp-dir)) "gf-guard-mv-symlink"))
         ) ;root
         (workspace (path->string (path-join (path root) "ws")))
         (outside (path->string (path-join (path root) "outside")))
         (link (path->string (path-join (path workspace) "link")))
        ) ;
    (when (path-exists? (path root))
      (rmtree root #t)
    ) ;when
    (path-mkdir workspace :parents #t :exist-ok #t)
    (path-mkdir outside :parents #t :exist-ok #t)
    (os-call (string-append "ln -s " outside " " link))
    (check (effect (check-bash "mv link newname" workspace default-policy))
      =>
      'allow
    ) ;check
    ;; 删除指向工作区外的符号链接本身：按目录项裁决，不跟随 referent，放行。
    (check (effect (check-bash "rm link" workspace default-policy)) => 'allow)
    (when (path-exists? (path root))
      (rmtree root #t)
    ) ;when
  ) ;let*
) ;unless

;; ---- globbing ----

;; 含活动 glob 模式的命令被明确拒绝，rule-id 为 block.globbing。
(check (effect (check-bash "rm *.log" ws default-policy)) => 'block)
(check (ids (check-bash "rm *.log" ws default-policy)) => '("block.globbing"))
(check (effect (check-bash "cat a*.txt" ws default-policy)) => 'block)
(check (effect (check-bash "ls ?" ws default-policy)) => 'block)
(check (effect (check-bash "cat [abc].scm" ws default-policy)) => 'block)
;; 命令组合中的 glob 成员被拒绝。
(check (effect (check-bash "echo a && rm *.tmp" ws default-policy)) => 'block)
;; 引号/转义保护的字面通配符不被拒绝。
(check (effect (check-bash "echo '*.log'" ws default-policy)) => 'allow)
(check (effect (check-bash "echo \\*.log" ws default-policy)) => 'allow)

(check-report)
