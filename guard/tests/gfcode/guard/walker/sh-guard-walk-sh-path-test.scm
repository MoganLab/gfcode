;; sh-path 节点在 Guard walker 中的兼容性：作为静态词参与命令解析，
;; 静态值与等价字符串一致；默认展开保留原始路径，不影响命令名与参数。
;;
;; 语法
;; ----
;; (sh-guard-walk ast) -> list?
;;
;; 参数
;; ----
;; ast : list?，含 sh-path 节点的 sh-stem AST。
;;
;; 返回值
;; ------
;; 含 sh-path 节点的 AST 解析出的命令调用与等价字符串参数一致。

(import (scheme base) (liii check) (gfcode guard walker))
(check-set-mode! 'report-failed)

(define (invocation-field inv key)
  (let ((e (assq key inv)))
    (if e (cdr e) #f)
  ) ;let
) ;define

;; sh-path 作为静态词：命令名、参数与字符串形式一致。
(let* ((ast (list 'rm (list 'sh-path "/tmp/build"))) (calls (sh-guard-walk ast)))
  (check-true (pair? calls))
  (let ((inv (car calls)))
    (check (invocation-field inv 'command) => "rm")
    (check (invocation-field inv 'args) => '("/tmp/build"))
  ) ;let
) ;let*

;; sh-path 与普通文件名、选项共存。
(let* ((ast (list 'cp "-r" (list 'sh-path "/tmp/src") "dest"))
       (calls (sh-guard-walk ast))
      ) ;
  (check-true (pair? calls))
  (let ((inv (car calls)))
    (check (invocation-field inv 'command) => "cp")
    (check (invocation-field inv 'args) => '("-r" "/tmp/src" "dest"))
  ) ;let
) ;let*

;; sh-path 作为命令头：仍按 basename 解析命令名。
(let* ((ast (list (list 'sh-path "/usr/bin/git") "status"))
       (calls (sh-guard-walk ast))
      ) ;
  (check-true (pair? calls))
  (let ((inv (car calls)))
    (check (invocation-field inv 'command) => "/usr/bin/git")
    (check (invocation-field inv 'args) => '("status"))
  ) ;let
) ;let*

(check-report)
