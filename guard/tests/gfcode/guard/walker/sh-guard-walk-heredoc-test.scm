;; sh-guard-walk-heredoc
;; heredoc 输入重定向的安全分析：加引号定界符的 heredoc 正文是纯字符串，
;; 不作命令分析；未加引号定界符的 heredoc 正文含命令替换（shell 会执行），
;; 需递归安全分析其中的写操作。heredoc 本身是输入重定向，无写目标。
;;
;; 语法
;; ----
;; (sh-guard-walk ast (cwd "."))
;;
;; 参数
;; ----
;; ast : pair?
;; bash->sh-stem 产生的 sh-stem。
;;
;; cwd : string?
;; 可选工作目录，用于解析相对写目标与 cd 跟踪；缺省 "."。
;;
;; 返回值
;; ----
;; list?
;; 加引号 heredoc 正文不产生嵌套调用，仅外层命令一条；未加引号 heredoc
;; 正文中的命令替换产生对应调用，其写目标按 cwd 解析。

(import (scheme base)
  (liii check)
  (liii os)
  (liii path)
  (liii gfsh parser)
  (gfcode guard walker)
) ;import
(check-set-mode! 'report-failed)

(define (field invocation key)
  (cdr (assq key invocation))
) ;define

(define (find-by-command calls name)
  (let loop
    ((rest calls))
    (cond ((null? rest) (error 'test-error "command not found"))
          ((equal? (field (car rest) 'command) name) (car rest))
          (else (loop (cdr rest)))
    ) ;cond
  ) ;let
) ;define

(define (target-name inv)
  (path-name (path (field inv 'write-target)))
) ;define

(define (target-parent-name inv)
  (path-name (path-parent (path (field inv 'write-target))))
) ;define

;; 加引号 heredoc：正文 $(...) 是字面文本，不执行，无嵌套调用，仅 cat 一条。
(let ((calls (sh-guard-walk (bash->sh-stem "cat <<'EOF'\n$(touch ../outside)\nEOF") "/ws")
      ) ;calls
     ) ;
  (check (length calls) => 1)
  (check (field (car calls) 'command) => "cat")
  (check (field (car calls) 'write-target) => #f)
) ;let

;; 未加引号 heredoc：正文命令替换被 shell 执行，需分析其写目标。
;; touch ../outside 解析到 ws 父目录外（工作区外）。
(let ((calls (sh-guard-walk (bash->sh-stem "cat <<EOF\n$(touch ../outside)\nEOF") "/ws")
      ) ;calls
     ) ;
  (let ((inv (find-by-command calls "touch")))
    (check (field inv 'command) => "touch")
    (check (target-name inv) => "outside")
    (check (target-parent-name inv) => (path-name (path-parent (path "/ws"))))
  ) ;let
) ;let

;; 未加引号 heredoc：正文内工作区相对写目标按 cwd 解析为工作区内。
(let ((calls (sh-guard-walk (bash->sh-stem "cat <<EOF\n$(touch a.txt)\nEOF") "/ws")))
  (let ((inv (find-by-command calls "touch")))
    (check (target-name inv) => "a.txt")
    (check (target-parent-name inv) => "ws")
  ) ;let
) ;let

;; 未加引号 heredoc 正文含 cd 后跟相对写：命令替换在子 shell 执行，
;; cd 不外泄到外层，但子 shell 内 touch 按子 shell 的 cwd（sub）解析。
(let ((calls (sh-guard-walk (bash->sh-stem "cat <<EOF\n$(cd sub; touch a.txt)\nEOF") "/ws")
      ) ;calls
     ) ;
  (let ((inv (find-by-command calls "touch")))
    (check (target-parent-name inv) => "sub")
  ) ;let
) ;let

;; 未加引号 heredoc 正文含普通命令（非写操作）也被分析。
(let ((calls (sh-guard-walk (bash->sh-stem "cat <<EOF\n$(date)\nEOF") "/ws")))
  (check (find-by-command calls "date") => (find-by-command calls "date"))
  (check (>= (length calls) 2) => #t)
) ;let

(check-report)
