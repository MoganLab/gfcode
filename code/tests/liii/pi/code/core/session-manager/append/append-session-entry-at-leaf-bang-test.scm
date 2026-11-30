;; append-session-entry-at-leaf!
;; 在调用方选定的分支写入条目，不从文件末行推断活动叶。
;;
;; 语法
;; ----
;; (append-session-entry-at-leaf! file leaf-id make-entry)
;;
;; 参数
;; ----
;; file : 会话文件路径或 #f。leaf-id : 父条目 id，#f 表示根。
;; make-entry : 接受新 id、父 id 与时间戳的条目构造过程。
;;
;; 返回值
;; ----
;; 成功返回新活动叶 id；no-session 返回 #f；未知叶或 header id 不可作为父条目。

(import (scheme base)
  (liii check)
  (liii path)
  (liii uuid)
  (liii json)
  (liii pi ai message)
  (liii pi code core session-entry)
  (liii pi code core session-manager)
  (liii pi code core session-projection)
  (liii pi code core compaction session)
) ;import
(check-set-mode! 'report-failed)

(define (note id parent ts)
  (pi-session-custom-message-entry id parent ts "plan" "only A" #f)
) ;define

(define (state id parent ts)
  (pi-session-custom-entry id parent ts "plan" "private")
) ;define
(check-false (append-session-entry-at-leaf! #f
               #f
               (lambda args (error "unexpected constructor"))
             ) ;append-session-entry-at-leaf!
) ;check-false

(define file (path-join (path-temp-dir) (uuid4)))

(define (contents entries leaf)
  (let*-values (((msgs state diag) (pi-build-session-projection entries leaf)))
    (map pi-user-message-content msgs)
  ) ;let*-values
) ;define
(dynamic-wind (lambda () (save-session-header! file "header" "ts" "/project"))
  (lambda ()
    (let* ((root (append-session-entry-at-leaf! file #f state))
           (a (append-session-entry-at-leaf! file root state))
           (b (append-session-entry-at-leaf! file root state))
           (new (append-session-entry-at-leaf! file a note))
           (entries (pi-read-session-entries file))
          ) ;
      (check (length entries) => 5)
      (check (json-ref (cadr entries) "parentId") => 'null)
      (check (json-ref (cadr entries) "data") => "private")
      (check (json-ref (car (reverse entries)) "parentId") => a)
      (check (contents entries new) => '("only A"))
      (check (contents entries b) => '())
      (check-catch 'value-error (append-session-entry-at-leaf! file "header" note))
      (check-catch 'value-error (append-session-entry-at-leaf! file "missing" note))
      (check (pi-read-session-entries file) => entries)
    ) ;let*
  ) ;lambda
  (lambda () (path-unlink file))
) ;dynamic-wind

(check-report)
