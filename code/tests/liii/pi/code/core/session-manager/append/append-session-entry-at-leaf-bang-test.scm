;; append-session-entry-at-leaf!
;; 在调用方选定的分支写入条目，不从文件末行推断活动叶。
;;
;; 语法
;; ----
;; (append-session-entry-at-leaf! file leaf-id make-entry)
;; (append-session-entry-at-leaf! file leaf-id make-entry verified-leaf?)
;;
;; 参数
;; ----
;; file : 会话文件路径或 #f。leaf-id : 父条目 id，#f 表示根。
;; make-entry : 接受新 id、父 id 与时间戳的条目构造过程。
;; verified-leaf? : 布尔（可选，默认 #f）。非 #t/#f 报 type-error。为 #t 时
;;   跳过父条目在会话文件中存在性的全量重读校验，适用于调用方已确认父
;;   条目有效的批量追加场景（如同一运行时内连续写入）；为 #f 时重新读取
;;   整个会话文件并逐行解析校验父条目存在。无论取值如何，leaf 都必须为
;;   #f 或非空字符串，42 或 "" 等非法 parentId 始终报 value-error。
;;
;; 返回值
;; ----
;; 成功返回新活动叶 id；no-session 返回 #f；未校验模式下未知叶或
;;   header id 不可作为父条目。校验模式下不重读文件，直接落盘。
;;   批量追加同一运行时内连续产生的条目时，首条用默认 verified-leaf? #f
;;   校验父条目，后续条目传 #t 复用上一条返回的新 id 作为父条目，避免
;;   每条都重读并逐行解析整个会话文件（复杂度从 O(N*M) 降为 O(N+M)）。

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

;; verified-leaf? 为 #t 时跳过全量重读校验，直接落盘。
;; 同一运行时连续写入时，首条校验后后续条目复用返回的新 id 作为父条目。
(let ((f2 (path-join (path-temp-dir) (uuid4))))
  (dynamic-wind (lambda () (save-session-header! f2 "header" "ts" "/project"))
    (lambda ()
      (let* ((root (append-session-entry-at-leaf! f2 #f state))
             (a (append-session-entry-at-leaf! f2 root state #t))
             (b (append-session-entry-at-leaf! f2 a state #t))
             (entries (pi-read-session-entries f2))
            ) ;
        (check (length entries) => 4)
        ;; 父链正确：a 的父是 root，b 的父是 a
        (check (json-ref (caddr entries) "parentId") => root)
        (check (json-ref (car (reverse entries)) "parentId") => a)
        ;; 投影能正确回放整条链
        (check (contents entries b) => '())
        (check (pi-read-session-entries f2) => entries)
      ) ;let*
    ) ;lambda
    (lambda () (path-unlink f2))
  ) ;dynamic-wind
) ;let

;; verified-leaf? 为 #t 时不再校验父条目存在性：传入不存在的父 id 也会落盘。
;; 这是预期行为：调用方负责保证 verified-leaf? #t 时父条目确实有效
;; （运行时在首条校验后才会置位该标志）。
(let ((f3 (path-join (path-temp-dir) (uuid4))))
  (dynamic-wind (lambda () (save-session-header! f3 "header" "ts" "/project"))
    (lambda ()
      (let* ((root (append-session-entry-at-leaf! f3 #f state))
             (orphan (append-session-entry-at-leaf! f3 "nonexistent" state #t))
             (entries (pi-read-session-entries f3))
            ) ;
        (check (length entries) => 3)
        (check (json-ref (car (reverse entries)) "parentId") => "nonexistent")
      ) ;let*
    ) ;lambda
    (lambda () (path-unlink f3))
  ) ;dynamic-wind
) ;let

;; verified-leaf? #f 与 #t 交钻：默认参数仍校验，#t 跳过。
;; 两者产出一致的父链结构（每条 parentId 指向前一条 id）。
(let ((f4 (path-join (path-temp-dir) (uuid4))))
  (define (chain-valid? entries)
    (let loop
      ((rest (cdr entries)))
      (cond ((null? (cdr rest)) #t)
            (else
              (and (equal? (json-ref (cadr rest) "parentId") (json-ref (car rest) "id"))
                (loop (cdr rest))
              ) ;and
            ) ;else
      ) ;cond
    ) ;let
  ) ;define
  (dynamic-wind (lambda () (save-session-header! f4 "header" "ts" "/project"))
    (lambda ()
      (let* ((root (append-session-entry-at-leaf! f4 #f state))
             (a (append-session-entry-at-leaf! f4 root state #t))
             (b (append-session-entry-at-leaf! f4 a state #t))
             (entries (pi-read-session-entries f4))
            ) ;
        (check (length entries) => 4)
        ;; 父链结构正确：每条的 parentId 等于前一条的 id
        (check (chain-valid? entries) => #t)
      ) ;let*
    ) ;lambda
    (lambda () (when (path-exists? f4) (path-unlink f4)))
  ) ;dynamic-wind
) ;let

(check-report)
